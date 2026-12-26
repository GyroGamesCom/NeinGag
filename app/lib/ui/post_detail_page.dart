import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/log.dart';
import '../core/settings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'comments_page.dart';
import 'media_player.dart';
import 'poll_view.dart';
import 'post_media_hero.dart';
import 'viewer/axis_drag.dart';
import 'viewer/interactive_pop_route.dart';
import 'viewer/media_dismiss.dart';
import 'viewer/media_posts.dart';
import 'viewer/next_post_pager.dart';
import 'viewer/stage_scroll.dart';
import 'viewer/swipe_back_area.dart';
import 'viewer/viewer_chrome.dart';
import 'viewer/viewer_image.dart';
import 'viewer/viewer_motion.dart';
import 'viewer/viewer_stage.dart';
import 'viewer/zoomable_media.dart';
import 'widgets.dart';

/// A media viewer with three vertical stages, see [ViewerStage].
///
/// Everything follows the finger: dragging vertically moves the edge between
/// the media and the comments, dragging the full-screen media down throws it
/// away. A short swipe to the right is enough to go back: the page slides off to
/// the feed by itself, or the media flies there when it fills the screen. The
/// picture zooms where it is.
///
/// The video player is shared with the feed card it was opened from, so
/// changing stages, opening the viewer or scrolling the comments never
/// rebuilds, reloads or restarts playback.
class PostDetailPage extends StatefulWidget {
  const PostDetailPage({
    super.key,
    required this.post,
    this.siblings,
    this.loadMoreSiblings,
    this.onPostChanged,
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

  /// Loads the list's next page and returns the whole list, so swiping through
  /// posts does not stop at the ones that were there when the viewer opened.
  final Future<List<Post>> Function()? loadMoreSiblings;

  /// Called with every post that is swiped to, so the list underneath can keep
  /// up.
  final ValueChanged<Post>? onPostChanged;

  /// Opens with the media filling the page and the comments hidden. Swiping
  /// up brings the comments in over the whole page.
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

class _PostDetailPageState extends State<PostDetailPage>
    with TickerProviderStateMixin {
  GlobalKey<GagVideoPlayerState> _videoKey = GlobalKey<GagVideoPlayerState>();
  late final List<Post> _posts;
  late final int _startIndex;
  int _index = 0;

  /// The stage the viewer rests at, or is on its way to.
  late ViewerStage _stage = widget.initiallyComments
      ? ViewerStage.comments
      : widget.initiallyExpanded
      ? ViewerStage.media
      : ViewerStage.split;

  /// Where the viewer is right now on the [ViewerStage] scale.
  late final AnimationController _stagePosition = AnimationController(
    vsync: this,
    upperBound: ViewerStage.comments.position,
    value: _stage.position,
  );

  /// The split view keeps a video's controls below the picture.
  late final Animation<double> _controlsOverlap = _stagePosition.drive(
    Tween(begin: 1, end: 0),
  );
  late final MediaDismissController _dismiss = MediaDismissController(
    vsync: this,
  );
  late final Listenable _movement = Listenable.merge([
    _stagePosition,
    _dismiss,
  ]);

  /// Updated on every layout; these values only stand in until the first one.
  StageGeometry _geometry = const StageGeometry(
    bodyHeight: 800,
    splitHeight: 352,
  );

  /// The stage a finger is dragging away from, null while nothing is held.
  ViewerStage? _dragFrom;

  /// Whether the drag that holds the stage started as a scroll of the comments
  /// and pulled past their top.
  bool _pulledByList = false;
  late final StageScrollBehavior _commentsScrollBehavior = StageScrollBehavior(
    StageScrollLink(
      consume: _pullStageFromList,
      isEngaged: () => _pulledByList,
    ),
  );

  bool _zoomed = false;

  /// Whether the title, the back button and a video's controls are shown over
  /// full-screen media. The other stages always show them.
  bool _chromeShown = false;

  /// Set while the comments-only stage hides the video, so playback can resume
  /// where it left off once the media becomes visible again. Only videos that
  /// were actually playing are resumed; a video the user paused stays paused.
  bool _resumeVideoAfterComments = false;

  Post get post =>
      _posts.isEmpty ? widget.post : _posts[_index.clamp(0, _posts.length - 1)];

  /// More posts are loaded once fewer than this many are left to swipe to.
  static const _postsAhead = 4;
  bool _loadingSiblings = false;
  final _pagerKey = GlobalKey<NextPostPagerState>();
  bool _preparedNext = false;

  /// The next post in this list that has something to show.
  int? get _nextIndex =>
      widget.siblings == null ? null : nextMediaPostIndex(_posts, _index);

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
    _chromeShown = _chromeShownByDefault;
    if (_stage == ViewerStage.comments) {
      // The viewer can open straight into the comments-only stage (the feed's
      // comment button). Pause the shared player once it is mounted, and
      // remember whether it was playing so revealing the media resumes it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _stage == ViewerStage.comments) {
          _pauseVideoForComments();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_preparedNext) return;
    _preparedNext = true;
    // Loading more tells the feed below to rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepareNext());
  }

  @override
  void dispose() {
    _stagePosition.dispose();
    _dismiss.dispose();
    super.dispose();
  }

  // Playback.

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

  // Stages.

  void _holdStage() {
    _stagePosition.stop();
    _dragFrom = _stage;
  }

  void _moveStage(double dy) {
    _stagePosition.value = _geometry.dragged(_stagePosition.value, dy);
  }

  /// Lets go of the stage with a vertical [velocity] in logical px/s.
  void _releaseStage(double velocity) {
    final from = _dragFrom;
    if (from == null) return;
    _dragFrom = null;
    final stage = settledStage(
      from: from,
      position: _stagePosition.value,
      velocity: velocity,
    );
    if (stage != from && _gestureHaptics) HapticFeedback.selectionClick();
    _settleAt(stage, velocity: velocity);
  }

  void _settleAt(ViewerStage stage, {double velocity = 0}) {
    final extent = math.max(1.0, _geometry.extentAt(_stagePosition.value));
    _stagePosition.animateWith(
      ViewerMotion.settle(
        from: _stagePosition.value,
        to: stage.position,
        velocity: -velocity / extent,
        unitsPerPixel: 1 / extent,
        reduceMotion: ViewerMotion.reduceMotion(context),
      ),
    );
    if (stage == _stage) return;
    if (stage == ViewerStage.comments) {
      _pauseVideoForComments();
    } else if (_stage == ViewerStage.comments) {
      _resumeVideoAfterCommentsIfNeeded();
    }
    if (stage == ViewerStage.media) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    setState(() {
      _stage = stage;
      _chromeShown = _chromeShownByDefault;
    });
  }

  /// The comment list offers every drag here first. Pulling past its top moves
  /// the stage, and going back up returns the stage before the list scrolls, so
  /// the comments stay under the finger the whole time.
  double _pullStageFromList(ScrollMetrics metrics, double offset) {
    if (offset > 0) {
      final pastTop = offset - metrics.extentBefore;
      if (pastTop <= 0) return offset;
      if (!_pulledByList) {
        _pulledByList = true;
        _holdStage();
      }
      _moveStage(pastTop);
      return offset - pastTop;
    }
    final from = _dragFrom;
    if (!_pulledByList || from == null) return offset;
    final pulled = math.max(
      0.0,
      _geometry.mediaHeight(_stagePosition.value) -
          _geometry.mediaHeight(from.position),
    );
    final undone = math.min(-offset, pulled);
    _moveStage(-undone);
    if (undone == pulled) {
      // Back where the pull began: from here on this is a normal scroll.
      _pulledByList = false;
      _dragFrom = null;
      _settleAt(from);
    }
    return offset + undone;
  }

  void _releaseListPull(double velocity) {
    if (!mounted || !_pulledByList) return;
    _pulledByList = false;
    _releaseStage(velocity);
  }

  bool _onCommentsScrollEnd(ScrollEndNotification notification) {
    _releaseListPull(
      notification.dragDetails?.velocity.pixelsPerSecond.dy ?? 0,
    );
    return false;
  }

  /// Normally the end of the scroll settles the stage. This catches a list that
  /// was replaced under the finger and never got to report its end.
  void _onCommentsPointerEnd(PointerEvent event) =>
      scheduleMicrotask(() => _releaseListPull(0));

  // Dragging the media.

  /// Whether the media fills the screen and is not on its way anywhere.
  bool get _restsAtMedia =>
      _stage == ViewerStage.media && _stagePosition.value < 0.01;

  /// Whether a swipe over the comments may move on to the next post. Only next
  /// to the media, where the swipe can be seen, and never while a comment is
  /// being written, as it would be lost.
  bool _canSwipeComments() =>
      _stage == ViewerStage.split &&
      MediaQuery.viewInsetsOf(context).bottom == 0;

  bool _throwsMediaAway(AxisDirection direction) =>
      _restsAtMedia && (direction == AxisDirection.down || _dismiss.isActive);

  bool _canDragMedia(AxisDirection direction) {
    if (_zoomed) return false;
    if (!_throwsMediaAway(direction)) return true;
    return _dismiss.canStart(InteractivePopRoute.maybeOf(context));
  }

  void _onMediaDragStart(AxisDirection direction, Offset position) {
    if (_throwsMediaAway(direction)) {
      _dismiss.start(
        context,
        position,
        heroTakesOver: _hasHero,
        haptics: _gestureHaptics,
      );
    } else {
      _holdStage();
    }
  }

  void _onMediaDragUpdate(Offset delta) {
    if (_dragFrom == null) {
      _dismiss.update(delta);
    } else {
      _moveStage(delta.dy);
    }
  }

  void _onMediaDragEnd(Velocity velocity) {
    if (_dragFrom == null) {
      _dismiss.end(velocity);
    } else {
      _releaseStage(velocity.pixelsPerSecond.dy);
    }
  }

  void _onMediaDragCancel() {
    if (_dragFrom == null) {
      _dismiss.cancel();
    } else {
      _releaseStage(0);
    }
  }

  // Media.

  /// Whether the picture flies back to the feed card when the viewer closes.
  bool get _hasHero =>
      widget.heroTag != null &&
      _index == _startIndex &&
      post.hasImage &&
      !post.hasVideo;

  bool get _chromeShownByDefault =>
      context.read<AppState>().settings.fullscreenOverlay;

  bool get _gestureHaptics => context.read<AppState>().settings.gestureHaptics;

  bool _isCovered(Post post, SettingsStore settings) =>
      post.nsfw && settings.safeBrowsing;

  /// In the full-screen stage a tap shows or hides the title, the back button
  /// and a video's controls. In the split stage it plays or pauses a video and
  /// opens a picture.
  void _onMediaTap() {
    if (_stage == ViewerStage.media) {
      setState(() => _chromeShown = !_chromeShown);
    } else if (post.hasVideo) {
      _videoKey.currentState?.togglePlay();
    } else {
      _settleAt(ViewerStage.media);
    }
  }

  void _onZoomChanged(bool zoomed) {
    if (zoomed && _stage != ViewerStage.media) _settleAt(ViewerStage.media);
    setState(() {
      _zoomed = zoomed;
      _chromeShown = !zoomed && _chromeShownByDefault;
    });
  }

  /// Has the next picture ready before it is swiped to, and more posts before
  /// the list runs out.
  void _prepareNext() {
    if (!mounted) return;
    final settings = context.read<AppState>().settings;
    if (!settings.swipeNextPost || widget.siblings == null) return;
    final next = _nextIndex;
    final image = next == null ? null : _posts[next].imageUrl;
    if (image != null &&
        image.isNotEmpty &&
        !_isCovered(_posts[next!], settings)) {
      precacheImage(
        CachedNetworkImageProvider(image, cacheManager: AppImageCache.manager),
        context,
        onError: (_, __) {},
      );
    }
    final ahead = _posts
        .skip(_index + 1)
        .where((post) => post.hasImage || post.hasVideo)
        .take(_postsAhead)
        .length;
    if (ahead < _postsAhead) _loadMoreSiblings();
  }

  Future<void> _loadMoreSiblings() async {
    final loadMore = widget.loadMoreSiblings;
    if (loadMore == null || _loadingSiblings) return;
    _loadingSiblings = true;
    try {
      final posts = await loadMore();
      if (!mounted) return;
      final known = {for (final post in _posts) post.id};
      final hadNext = _nextIndex != null;
      setState(() => _posts.addAll(posts.where((post) => known.add(post.id))));
      if (!hadNext && _nextIndex != null) _prepareNext();
    } catch (e) {
      logError('Failed to load more posts for the viewer: $e');
    } finally {
      _loadingSiblings = false;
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
      _pulledByList = false;
      _dragFrom = null;
      _zoomed = false;
      // Unlike the post that was opened from the feed, nobody has read this
      // one's title yet. A video still starts without anything over it.
      _chromeShown = !post.hasVideo || _chromeShownByDefault;
    });
    widget.onPostChanged?.call(post);
    _prepareNext();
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

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppState>().settings;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safeTop = MediaQuery.paddingOf(context).top;
    // The back button stays on for screen readers, and where there is no media
    // to tap to bring it up.
    final chromeVisible =
        _chromeShown ||
        _stage != ViewerStage.media ||
        MediaQuery.accessibleNavigationOf(context) ||
        _isCovered(post, settings) ||
        !(post.hasImage || post.hasVideo);
    final media = _mediaStage(settings, chromeVisible);
    final comments = _commentsStage(safeTop);

    return SwipeBackArea(
      canSwipe: () => !_zoomed,
      haptics: settings.gestureHaptics,
      child: AnimatedBuilder(
        animation: _movement,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: _statusBarStyle(dark: dark, safeTop: safeTop),
          child: child!,
        ),
        child: Scaffold(
          // [_backdrop] is the background; it has to be able to fade.
          backgroundColor: Colors.transparent,
          body: Stack(
            fit: StackFit.expand,
            children: [
              _backdrop(),
              LayoutBuilder(
                builder: (context, constraints) {
                  _geometry = StageGeometry.fit(
                    bodyHeight: constraints.maxHeight,
                    keyboard: keyboard,
                  );
                  return AnimatedBuilder(
                    animation: _stagePosition,
                    builder: (context, _) => _stages(media, comments),
                  );
                },
              ),
              Positioned(
                top: 0,
                left: 0,
                child: _backButton(chromeVisible, safeTop),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// White icons over the media, and whatever suits the theme over the comments
  /// or over the feed once it shows through.
  SystemUiOverlayStyle _statusBarStyle({
    required bool dark,
    required double safeTop,
  }) {
    final behindMedia =
        _geometry.mediaHeight(_stagePosition.value) > safeTop / 2 &&
        _dismiss.progress < 0.5;
    return behindMedia || dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
  }

  Widget _backdrop() {
    return AnimatedBuilder(
      animation: _dismiss,
      builder: (context, _) => ColoredBox(
        color: Colors.black.withValues(alpha: _dismiss.backdropOpacity),
      ),
    );
  }

  Widget _stages(Widget media, Widget comments) {
    final mediaHeight = _geometry.mediaHeight(_stagePosition.value);
    final split = _geometry.splitHeight;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: mediaHeight,
          child: _clippedStage(minHeight: split, child: media),
        ),
        Positioned(
          top: mediaHeight,
          left: 0,
          right: 0,
          bottom: 0,
          child: _clippedStage(
            minHeight: _geometry.bodyHeight - split,
            child: comments,
          ),
        ),
      ],
    );
  }

  /// Lays the child out at a stable height while the surrounding stage clips
  /// it. This keeps the video and comments from reflowing or overflowing while
  /// their visible area shrinks to zero.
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

  Widget _backButton(bool visible, double safeTop) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 160),
      child: IgnorePointer(
        ignoring: !visible,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.only(left: 6, top: 6),
            child: AnimatedBuilder(
              animation: _movement,
              builder: (context, _) {
                final overComments = viewerHeaderCollapse(
                  panelTop: _geometry.mediaHeight(_stagePosition.value),
                  safeTop: safeTop,
                );
                return Opacity(
                  opacity: _dismiss.chromeOpacity,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      Icons.arrow_back,
                      color: Color.lerp(Colors.white, onSurface, overComments),
                    ),
                    tooltip: 'Back',
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _mediaStage(SettingsStore settings, bool chromeVisible) {
    return Semantics(
      container: true,
      customSemanticsActions: {
        if (_stage == ViewerStage.media)
          const CustomSemanticsAction(label: 'Show comments'): () =>
              _settleAt(ViewerStage.comments)
        else
          const CustomSemanticsAction(label: 'Show full screen'): () =>
              _settleAt(ViewerStage.media),
        if (settings.swipeNextPost && _nextIndex != null)
          const CustomSemanticsAction(label: 'Next post'): _nextPost,
      },
      // Deeper than the page's own swipe back, so full-screen media goes first.
      child: MediaSwipeBackDetector(
        controller: _dismiss,
        canSwipe: () => _restsAtMedia && !_zoomed,
        heroTakesOver: _hasHero,
        haptics: settings.gestureHaptics,
        child: AxisDragDetector(
          axis: Axis.vertical,
          canStart: _canDragMedia,
          onStart: _onMediaDragStart,
          onUpdate: _onMediaDragUpdate,
          onEnd: _onMediaDragEnd,
          onCancel: _onMediaDragCancel,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MediaDismissTransform(
                controller: _dismiss,
                child: NextPostPager(
                  key: _pagerKey,
                  enabled: () =>
                      settings.swipeNextPost &&
                      widget.siblings != null &&
                      !_zoomed &&
                      !_dismiss.isActive,
                  next: _nextPreview(settings),
                  onNext: _nextPost,
                  onEnd: _loadMoreSiblings,
                  haptics: settings.gestureHaptics,
                  child: _media(settings, chromeVisible),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  opacity: chromeVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: _fadingChrome(ViewerTitleBar(title: post.title)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Fades [child] as soon as the media is being thrown away.
  Widget _fadingChrome(Widget child) {
    return AnimatedBuilder(
      animation: _dismiss,
      child: child,
      builder: (context, child) =>
          Opacity(opacity: _dismiss.chromeOpacity, child: child),
    );
  }

  Widget _media(SettingsStore settings, bool chromeVisible) {
    if (_isCovered(post, settings)) {
      return SensitivePostCover(onTurnOff: _turnOffSafeBrowsing);
    }
    if (post.hasVideo) return _video(settings, chromeVisible);
    if (post.hasImage) return _photo(settings);
    return const Center(
      child: Icon(Icons.hide_image_outlined, color: Colors.white, size: 48),
    );
  }

  Widget _video(SettingsStore settings, bool chromeVisible) {
    return GagVideoPlayer(
      key: _videoKey,
      url: post.videoUrl!,
      // Do not start a video that is already hidden behind the comments-only
      // stage. A shared feed video that is already playing is paused by
      // [_pauseVideoForComments] and handed back on reveal.
      autoPlay: settings.autoplayVideos && _stage != ViewerStage.comments,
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
      backgroundColor: Colors.transparent,
      surfaceBuilder: (context, picture, overlay) => ZoomableMedia(
        onDoubleTap: () => _videoKey.currentState?.togglePlay(),
        onTap: _onMediaTap,
        onZoomChanged: _onZoomChanged,
        overlay: overlay,
        child: picture,
      ),
      controlsOverlap: _controlsOverlap,
      controlsBuilder: (_, controls) => _fadingChrome(
        AnimatedBuilder(
          animation: _controlsOverlap,
          child: controls,
          builder: (context, child) => ViewerVideoControls(
            visible: chromeVisible,
            fullScreen: _controlsOverlap.value.clamp(0.0, 1.0),
            child: child!,
          ),
        ),
      ),
    );
  }

  Widget _photo(SettingsStore settings) {
    Widget image = ViewerImage(url: post.imageUrl!);
    final heroTag = widget.heroTag;
    if (heroTag != null && _hasHero) {
      image = HeroMode(
        enabled: _stage != ViewerStage.comments,
        child: PostMediaHero(tag: heroTag, post: post, child: image),
      );
    }
    return Semantics(
      container: true,
      image: true,
      label: post.title.isNotEmpty ? post.title : 'Post image',
      child: ZoomableMedia(
        key: ValueKey('photo-${post.id}'),
        doubleTapToZoom: settings.doubleTapFullscreen,
        onTap: _onMediaTap,
        onZoomChanged: _onZoomChanged,
        child: image,
      ),
    );
  }

  /// What slides in while swiping to the next post. A still is enough: the real
  /// media takes its place once the swipe has settled.
  Widget? _nextPreview(SettingsStore settings) {
    final index = _nextIndex;
    if (!settings.swipeNextPost || index == null) return null;
    final next = _posts[index];
    if (_isCovered(next, settings)) {
      return SensitivePostCover(onTurnOff: _turnOffSafeBrowsing);
    }
    final image = next.imageUrl;
    if (image == null || image.isEmpty) return const SizedBox.expand();
    return ViewerImage(url: image);
  }

  Widget _commentsStage(double safeTop) {
    final fullScreen = _stage == ViewerStage.comments;
    final header = Semantics(
      container: true,
      customSemanticsActions: {
        CustomSemanticsAction(
          label: fullScreen ? 'Show media' : 'Show comments full screen',
        ): () =>
            _settleAt(fullScreen ? ViewerStage.split : ViewerStage.comments),
      },
      child: AnimatedBuilder(
        animation: _stagePosition,
        builder: (context, _) => ViewerCommentsHeader(
          post: post,
          panelTop: _geometry.mediaHeight(_stagePosition.value),
          safeTop: safeTop,
        ),
      ),
    );
    return NextPostSwipeArea(
      pager: _pagerKey,
      enabled: _canSwipeComments,
      child: AxisDragDetector(
        axis: Axis.vertical,
        // The list below scrolls itself; this covers the header and whatever
        // stands in for the list while it loads or is empty.
        canStart: (direction) =>
            direction == AxisDirection.down ||
            _stagePosition.value < ViewerStage.comments.position,
        onStart: (_, __) => _holdStage(),
        onUpdate: (delta) => _moveStage(delta.dy),
        onEnd: (velocity) => _releaseStage(velocity.pixelsPerSecond.dy),
        onCancel: () => _releaseStage(0),
        child: Listener(
          onPointerUp: _onCommentsPointerEnd,
          onPointerCancel: _onCommentsPointerEnd,
          // A Material, so taps on comments show their ink on top of it.
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              children: [
                header,
                Expanded(
                  child: NotificationListener<ScrollEndNotification>(
                    onNotification: _onCommentsScrollEnd,
                    child: ScrollConfiguration(
                      behavior: _commentsScrollBehavior,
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
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
