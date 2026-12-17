import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/settings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'comments_page.dart';
import 'fullscreen_media_page.dart';
import 'horizontal_swipe_detector.dart';
import 'media_player.dart';
import 'page_routes.dart';
import 'poll_view.dart';
import 'post_media_hero.dart';
import 'widgets.dart';

/// The three ways to look at a post.
enum _ViewerStage {
  /// Photo/video fills the screen, comments are hidden.
  media,

  /// Media on top, comments underneath.
  split,

  /// Comments fill the screen, media is hidden.
  comments,
}

/// A media viewer with three vertical stages.
///
/// Swipe up to move toward the comments (media -> split -> comments) and
/// swipe down to move back toward the media (comments -> split -> media).
/// The video player is shared with the feed card it was opened from, so
/// changing stages, opening the viewer or scrolling the comments never
/// rebuilds, reloads or restarts playback.
class PostDetailPage extends StatefulWidget {
  const PostDetailPage({
    super.key,
    required this.post,
    this.siblings,
    this.initiallyExpanded = false,
    this.initiallyComments = false,
    this.focusCommentId,
    this.initialVideoPosition,
    this.heroTag,
  });

  final Post post;

  /// The feed (or other list) this post came from. When provided, swiping left
  /// on the media advances to the next media post in the list.
  final List<Post>? siblings;

  /// Opens with the media filling the page and the comments hidden. Swiping
  /// up twice reveals the split view and then the comments.
  final bool initiallyExpanded;

  /// Opens with the comments filling the page while the media is still
  /// mounted underneath (clipped to zero height), so swiping down reveals the
  /// split view and then the media as usual. This is what the feed's comment
  /// button uses.
  final bool initiallyComments;
  final Duration? initialVideoPosition;

  /// A comment to scroll to and highlight once the comment list loads. Used by
  /// notifications so a tap lands on the exact comment being notified about.
  final String? focusCommentId;

  /// Shared-element tag connecting this viewer's media to the feed card it was
  /// opened from. Only used for still images; removed after swiping to another
  /// post or when the media is hidden behind the comments-only stage.
  final Object? heroTag;

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  GlobalKey<GagVideoPlayerState> _videoKey = GlobalKey<GagVideoPlayerState>();
  late _ViewerStage _stage = widget.initiallyComments
      ? _ViewerStage.comments
      : widget.initiallyExpanded
      ? _ViewerStage.media
      : _ViewerStage.split;
  late final List<Post> _posts;
  late final int _startIndex;
  int _index = 0;
  double _mediaDragDistance = 0;
  double _commentsDragDistance = 0;
  double _commentsHeaderDragDistance = 0;
  bool _commentsAtTop = true;
  bool _chromeVisible = true;

  /// True while the comments panel is showing a focused "Continue this
  /// thread" view, which claims the right-swipe gesture to go back one level.
  bool _threadFocused = false;

  /// Set while the comments-only stage hides the video, so playback can resume
  /// where it left off once the media becomes visible again. Only videos that
  /// were actually playing are resumed; a video the user paused stays paused.
  bool _resumeVideoAfterComments = false;

  Post get post =>
      _posts.isEmpty ? widget.post : _posts[_index.clamp(0, _posts.length - 1)];

  /// The next post in this list that has something to show fullscreen.
  int? get _nextIndex {
    if (widget.siblings == null) return null;
    return nextMediaPostIndex(_posts, _index);
  }

  bool get _hasNextPost => _nextIndex != null;

  @override
  void initState() {
    super.initState();
    final siblings = widget.siblings;
    if (siblings == null) {
      _posts = <Post>[widget.post];
      _index = 0;
    } else {
      final list = <Post>[...siblings];
      var index = list.indexWhere((p) => p.id == widget.post.id);
      if (index < 0) {
        list.insert(0, widget.post);
        index = 0;
      }
      _posts = list;
      _index = index;
    }
    _startIndex = _index;
    if (_stage == _ViewerStage.comments) {
      // The viewer can open straight into the comments-only stage (the feed's
      // comment button). Pause the shared player once it is mounted, and
      // remember whether it was playing so revealing the media resumes it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _stage == _ViewerStage.comments) {
          _pauseVideoForComments();
        }
      });
    }
  }

  Future<void> _openFullscreen() async {
    final videoState = _videoKey.currentState;
    final wasPlaying = videoState?.isPlaying ?? false;
    final sharedVideo = videoState?.controller;
    var lastPosition = videoState?.position ?? Duration.zero;
    videoState?.pause();
    final mediaPosts = fullscreenMediaPosts(_posts);
    final mediaIndex = mediaPosts.indexWhere((p) => p.id == post.id);
    var finalIndex = _index;
    await Navigator.of(context).push(
      InstantPageRoute<void>(
        builder: (_) => FullscreenMediaPage(
          posts: mediaPosts,
          initialIndex: mediaIndex < 0 ? 0 : mediaIndex,
          // Tapping a picture that already fills the page zooms straight in
          // instead of opening at the slightly enlarged resting scale.
          initialScale: _stage == _ViewerStage.media
              ? FullscreenMediaPage.zoomedPhotoScale
              : null,
          showOverlay: context.read<AppState>().settings.fullscreenOverlay,
          initialVideoPosition: lastPosition,
          onPositionChanged: post.hasVideo
              ? (position) => lastPosition = position
              : null,
          onIndexChanged: (index) {
            if (index < 0 || index >= mediaPosts.length) return;
            final mapped = _posts.indexWhere(
              (p) => p.id == mediaPosts[index].id,
            );
            if (mapped >= 0) finalIndex = mapped;
          },
        ),
      ),
    );
    if (!mounted) return;
    if (finalIndex != _index) {
      setState(() {
        _index = finalIndex.clamp(0, _posts.length - 1);
        _videoKey = GlobalKey<GagVideoPlayerState>();
        _threadFocused = false;
      });
      return;
    }
    // A shared controller stayed live the whole time, so only a player that
    // was recreated needs to be moved back to the last known position.
    if (post.hasVideo && sharedVideo == null && lastPosition > Duration.zero) {
      await videoState?.seekTo(lastPosition);
    }
    if (wasPlaying) videoState?.play();
  }

  void _commentsInteracted() {
    if (context.read<AppState>().settings.keepVideoPlaying) return;
    _videoKey.currentState?.pause();
  }

  /// The comments-only stage clips the media to zero height, so a playing
  /// video would otherwise keep running out of sight. Pause it and remember
  /// the playback state for when the media is revealed again.
  void _pauseVideoForComments() {
    if (!post.hasVideo) return;
    final player = _videoKey.currentState;
    _resumeVideoAfterComments = player?.isPlaying ?? false;
    player?.pause();
  }

  /// Called when leaving the comments-only stage while the media is visible
  /// again: continue the video only if it was playing before it was hidden.
  void _resumeVideoAfterCommentsIfNeeded() {
    final shouldResume = _resumeVideoAfterComments;
    _resumeVideoAfterComments = false;
    if (shouldResume && post.hasVideo) _videoKey.currentState?.play();
  }

  void _setStage(_ViewerStage stage) {
    if (stage == _stage) return;
    final leavingComments = _stage == _ViewerStage.comments;
    if (stage == _ViewerStage.comments) {
      _pauseVideoForComments();
    } else if (leavingComments) {
      _resumeVideoAfterCommentsIfNeeded();
    }
    if (stage == _ViewerStage.media) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    setState(() {
      _stage = stage;
      _chromeVisible = true;
    });
  }

  /// In the fullscreen stage a tap hides or reveals the top controls. In the
  /// split stage the same tap keeps the old play/pause behaviour.
  void _onMediaTap() {
    if (_stage == _ViewerStage.media) {
      setState(() => _chromeVisible = !_chromeVisible);
      return;
    }
    if (post.hasVideo) _videoKey.currentState?.togglePlay();
  }

  void _nextStage() {
    switch (_stage) {
      case _ViewerStage.media:
        _setStage(_ViewerStage.split);
      case _ViewerStage.split:
        _setStage(_ViewerStage.comments);
      case _ViewerStage.comments:
        break;
    }
  }

  void _previousStage() {
    switch (_stage) {
      case _ViewerStage.comments:
        _setStage(_ViewerStage.split);
      case _ViewerStage.split:
        _setStage(_ViewerStage.media);
      case _ViewerStage.media:
        Navigator.of(context).maybePop();
    }
  }

  /// Moves the viewer to the next post with media. Called by a left swipe on
  /// the media when the setting is enabled.
  void _nextPost() {
    final next = _nextIndex;
    if (next == null) return;
    // Stop the video that is being replaced so its audio does not keep playing
    // underneath the next post.
    _videoKey.currentState?.pause();
    setState(() {
      _index = next;
      // Recreating the key gives the new video its own controller instead of
      // reusing the previous post's URL.
      _videoKey = GlobalKey<GagVideoPlayerState>();
      _resumeVideoAfterComments = false;
      _mediaDragDistance = 0;
      _commentsAtTop = true;
      _threadFocused = false;
      _chromeVisible = true;
    });
  }

  /// A right swipe anywhere in the viewer returns straight to the feed, no
  /// matter which stage (media, split or comments) is visible.
  void _popToFeed() => Navigator.of(context).maybePop();

  void _onMediaDragStart(DragStartDetails details) {
    _mediaDragDistance = 0;
  }

  void _onMediaDragUpdate(DragUpdateDetails details) {
    _mediaDragDistance += details.delta.dy;
  }

  void _onMediaDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final dy = _mediaDragDistance;
    _mediaDragDistance = 0;
    if (velocity < -180 || dy < -60) {
      _nextStage();
    } else if (velocity > 180 || dy > 60) {
      _previousStage();
    }
  }

  bool _onCommentsScroll(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      _commentsAtTop = notification.metrics.extentBefore <= 0.5;
    }
    return false;
  }

  void _onCommentsPointerDown(PointerDownEvent event) {
    _commentsDragDistance = 0;
  }

  void _onCommentsPointerMove(PointerMoveEvent event) {
    if (_commentsAtTop) {
      _commentsDragDistance += event.delta.dy;
    } else {
      _commentsDragDistance = 0;
    }
  }

  void _onCommentsPointerUp(PointerUpEvent event) {
    final dy = _commentsDragDistance;
    _commentsDragDistance = 0;
    if (_commentsAtTop && dy > 60) _previousStage();
  }

  void _onCommentsPointerCancel(PointerCancelEvent event) {
    _commentsDragDistance = 0;
  }

  void _onCommentsHeaderDragStart(DragStartDetails details) {
    _commentsHeaderDragDistance = 0;
  }

  void _onCommentsHeaderDragUpdate(DragUpdateDetails details) {
    _commentsHeaderDragDistance += details.delta.dy;
  }

  void _onCommentsHeaderDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final dy = _commentsHeaderDragDistance;
    _commentsHeaderDragDistance = 0;
    // Swiping up on the comments bar expands comments to fill the screen,
    // just like swiping up on the media above it.
    if (velocity < -180 || dy < -60) _nextStage();
  }

  void _onCommentsHeaderDragCancel() {
    _commentsHeaderDragDistance = 0;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final settings = app.settings;
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final dark = theme.brightness == Brightness.dark;
    // In the fullscreen media stage the overlay is opt-in; the split and
    // comments stages keep the normal chrome.
    final chromeVisible =
        _chromeVisible &&
        (settings.fullscreenOverlay || _stage != _ViewerStage.media);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _stage == _ViewerStage.comments
          ? (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final bodyHeight = constraints.maxHeight;
                var splitMediaHeight = keyboard > 0
                    ? 120.0
                    : (bodyHeight * 0.44).clamp(180.0, 470.0);
                splitMediaHeight = splitMediaHeight.clamp(0.0, bodyHeight);
                final commentsFullHeight = bodyHeight - splitMediaHeight;
                final mediaHeight = switch (_stage) {
                  _ViewerStage.media => bodyHeight,
                  _ViewerStage.split => splitMediaHeight,
                  _ViewerStage.comments => 0.0,
                };
                final commentsHeight = bodyHeight - mediaHeight;

                return Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: mediaHeight,
                      width: double.infinity,
                      child: _clippedStage(
                        minHeight: splitMediaHeight,
                        child: _media(settings, chromeVisible),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      height: commentsHeight,
                      width: double.infinity,
                      child: _clippedStage(
                        minHeight: commentsFullHeight,
                        child: _commentsPanel(),
                      ),
                    ),
                  ],
                );
              },
            ),
            Positioned(
              top: 0,
              left: 0,
              child: AnimatedOpacity(
                opacity: chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 160),
                child: IgnorePointer(
                  ignoring: !chromeVisible,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6, top: 6),
                      child: IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: Icon(
                          Icons.arrow_back,
                          color: _stage == _ViewerStage.comments
                              ? theme.colorScheme.onSurface
                              : Colors.white,
                        ),
                        tooltip: 'Back',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Lays the child out at a stable height while the surrounding animated
  /// container clips it. This keeps the video and comments from reflowing or
  /// overflowing while their visible area animates to zero.
  Widget _clippedStage({required double minHeight, required Widget child}) {
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = math.max(constraints.maxHeight, minHeight);
          return OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: height,
            maxHeight: height,
            child: SizedBox(height: height, child: child),
          );
        },
      ),
    );
  }

  Future<void> _turnOffSafeBrowsing() async {
    final app = context.read<AppState>();
    try {
      await app.setSafeBrowsing(false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Could not turn off safe browsing: $e')),
          );
      }
    }
  }

  Widget _media(SettingsStore settings, bool chromeVisible) {
    final showControls = post.hasVideo;
    // The custom route has no Cupertino edge-swipe gesture of its own, so the
    // swipe detectors accept the full width including the left edge.
    final viewer = HorizontalSwipeDetector(
      direction: SwipeDirection.right,
      ignoreBottomHeight: showControls ? 120 : 0,
      onSwipe: _popToFeed,
      child: HorizontalSwipeDetector(
        direction: SwipeDirection.left,
        enabled: settings.swipeNextPost && _hasNextPost,
        ignoreBottomHeight: showControls ? 120 : 0,
        onSwipe: _nextPost,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragStart: _onMediaDragStart,
          onVerticalDragUpdate: _onMediaDragUpdate,
          onVerticalDragEnd: _onMediaDragEnd,
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (post.nsfw && settings.safeBrowsing)
                  SensitivePostCover(onTurnOff: _turnOffSafeBrowsing)
                else if (post.hasVideo)
                  GagVideoPlayer(
                    key: _videoKey,
                    url: post.videoUrl!,
                    // Do not start a video that is already hidden behind the
                    // comments-only stage. A shared feed video that is already
                    // playing is paused by [_pauseVideoForComments] and handed
                    // back on reveal.
                    autoPlay:
                        settings.autoplayVideos &&
                        _stage != _ViewerStage.comments,
                    soundEnabled: settings.playVideoSound,
                    onToggleSound: settings.imagesOnlyFeed
                        ? null
                        : () {
                            final app = context.read<AppState>();
                            app.setVideoSound(!app.settings.videoSound);
                          },
                    fallbackImageUrl: post.imageUrl,
                    initialPosition: _index == _startIndex
                        ? widget.initialVideoPosition
                        : null,
                    onTap: _onMediaTap,
                    onDoubleTap: () => _videoKey.currentState?.togglePlay(),
                  )
                else if (post.hasImage)
                  Semantics(
                    container: true,
                    image: true,
                    label: post.title.isNotEmpty ? post.title : 'Post image',
                    onTap: _onMediaTap,
                    child: GestureDetector(
                      onTap: _onMediaTap,
                      onDoubleTap: settings.doubleTapFullscreen
                          ? _openFullscreen
                          : null,
                      child: CachedNetworkImage(
                        cacheManager: AppImageCache.manager,
                        imageUrl: post.imageUrl!,
                        fit: BoxFit.contain,
                        placeholder: (_, __) =>
                            const Center(child: CircularProgressIndicator()),
                        errorWidget: (_, __, ___) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white,
                          size: 48,
                        ),
                      ),
                    ),
                  )
                else
                  const Center(
                    child: Icon(
                      Icons.hide_image_outlined,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                _mediaTopBar(_chromeVisible),
              ],
            ),
          ),
        ),
      ),
    );
    final heroTag = widget.heroTag;
    if (heroTag == null ||
        _index != _startIndex ||
        _stage == _ViewerStage.comments ||
        !post.hasImage ||
        post.hasVideo) {
      return viewer;
    }
    return PostMediaHero(tag: heroTag, post: post, child: viewer);
  }

  Widget _mediaTopBar(bool visible) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: IgnorePointer(
          ignoring: !visible,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 6),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(width: 52),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(
                            top: 2,
                            right: 12,
                            bottom: 10,
                          ),
                          child: Text(
                            post.title.isEmpty ? 'Post' : post.title,
                            softWrap: true,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _commentsPanel() {
    final theme = Theme.of(context);
    final commentsOnly = _stage == _ViewerStage.comments;
    final header = Container(
      constraints: commentsOnly ? const BoxConstraints(minHeight: 56) : null,
      padding: EdgeInsets.fromLTRB(commentsOnly ? 56 : 16, 10, 16, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.mode_comment_outlined, size: 18),
          const SizedBox(width: 8),
          Text(
            'Comments',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${post.commentsCount}',
            style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
          ),
          const Spacer(),
          if (post.tags.isNotEmpty)
            Flexible(
              child: Text(
                post.tags.take(3).map((t) => '#$t').join(' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
        ],
      ),
    );

    final swipeableHeader = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: _onCommentsHeaderDragStart,
      onVerticalDragUpdate: _onCommentsHeaderDragUpdate,
      onVerticalDragEnd: _onCommentsHeaderDragEnd,
      onVerticalDragCancel: _onCommentsHeaderDragCancel,
      child: header,
    );

    return HorizontalSwipeDetector(
      direction: SwipeDirection.right,
      enabled: !_threadFocused,
      onSwipe: _popToFeed,
      child: ColoredBox(
        color: theme.colorScheme.surface,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onCommentsPointerDown,
          onPointerMove: _onCommentsPointerMove,
          onPointerUp: _onCommentsPointerUp,
          onPointerCancel: _onCommentsPointerCancel,
          child: Column(
            children: [
              if (commentsOnly)
                SafeArea(bottom: false, child: swipeableHeader)
              else
                swipeableHeader,
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onCommentsScroll,
                  child: CommentsPage(
                    key: ValueKey('comments-${post.id}'),
                    post: post,
                    embedded: true,
                    focusCommentId: widget.focusCommentId,
                    header: post.isPoll
                        ? PollView(
                            post: post,
                            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                          )
                        : null,
                    onInteract: _commentsInteracted,
                    onThreadFocusChanged: (focused) {
                      if (!mounted || focused == _threadFocused) return;
                      setState(() => _threadFocused = focused);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
