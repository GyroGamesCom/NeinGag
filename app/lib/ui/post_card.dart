import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../core/media_download.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'media_player.dart';
import 'page_routes.dart';
import 'post_card/actions_row.dart';
import 'post_card/feed_follower.dart';
import 'post_card/feed_poster.dart';
import 'post_detail_page.dart';
import 'post_media_hero.dart';
import 'poll_view.dart';
import 'profile/profile_page.dart';
import 'tag_feed_page.dart';
import 'widgets.dart';

class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    this.siblings,
    this.loadMoreSiblings,
    this.onVote,
    this.onBlocked,
    this.onDeleted,
    this.trackSeen = true,
  });

  final Post post;

  /// The list this card belongs to, used to open the next post when swiping
  /// left in the post viewer.
  final List<Post>? siblings;

  /// Loads the list's next page and returns the whole list. Lets the viewer
  /// swipe on past the posts that are loaded already.
  final Future<List<Post>> Function()? loadMoreSiblings;
  final Future<void> Function(Post post, int score)? onVote;
  final VoidCallback? onBlocked;

  /// Called after this post was deleted on 9GAG, so the owning list can drop
  /// it immediately.
  final VoidCallback? onDeleted;
  final bool trackSeen;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  /// Shape of a video card when neither the video nor its poster says.
  static const _unknownVideoAspectRatio = 4 / 3;

  /// Height of the seek bar and buttons at the bottom of [GagVideoPlayer].
  static const _videoControlsHeight = 64.0;

  /// Share of a card, or of the screen, that has to be visible for the post to
  /// be looked at.
  static const _lookedAtShare = 0.55;

  /// How long a post has to stay on screen before it counts as looked at.
  /// Visibility is sampled often so videos react quickly; without this pause a
  /// fling would start every video, and mark every post as seen, on its way.
  static const _dwell = Duration(milliseconds: 200);

  /// The card whose video the user picked by playing or opening it. While that
  /// video is on screen, its neighbours must not autoplay and cut it off.
  static _PostCardState? _pickedVideo;

  final _videoKey = GlobalKey<GagVideoPlayerState>();

  /// Unique to this card instance so the same post appearing in another feed
  /// tab can never collide with this card's shared-element flight.
  final Object _mediaHeroTag = Object();

  // VisibilityDetector tracks instances globally by key, so keys must be
  // unique across every mounted feed card (the same post can exist in several
  // feed tabs at once).
  final Key _seenVisibilityKey = UniqueKey();
  final Key _videoVisibilityKey = UniqueKey();
  bool _saved = false;
  bool _seenReported = false;
  bool _inlineVideoStarted = false;
  bool _inlineVideoVisible = false;
  bool _routeOpen = false;

  /// Whether nothing (viewer, menu, dialog) covers the page this card is on.
  /// Swiping a viewer away paints the feed underneath it long before the user
  /// has decided to go back, so being painted alone must not start a video.
  bool _onTop = true;

  /// The video came into view underneath a page that is being swiped away.
  bool _peeking = false;

  /// The video came into view and has not been started for it yet.
  bool _autoplayPending = false;
  Timer? _autoplayTimer;
  Timer? _seenTimer;

  Post get post => widget.post;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void didUpdateWidget(PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id == post.id) return;
    // Lists without keyed cards (saved, search, profile) hand this state the
    // next post when the one it belonged to is removed.
    _saved = false;
    _seenReported = false;
    _seenTimer?.cancel();
    _seenTimer = null;
    _inlineVideoStarted = false;
    _autoplayPending = _inlineVideoVisible;
    _loadSaved();
  }

  @override
  void dispose() {
    _autoplayTimer?.cancel();
    _seenTimer?.cancel();
    if (_pickedVideo == this) _pickedVideo = null;
    super.dispose();
  }

  void _loadSaved() {
    final id = post.id;
    context.read<AppState>().db.isLocalSaved(id).then((saved) {
      if (mounted && post.id == id) setState(() => _saved = saved);
    });
  }

  /// Shows [message] right away instead of queueing it behind older ones.
  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _vote(int score) async {
    try {
      await (widget.onVote ?? _voteWithoutFeed)(post, score);
    } catch (e) {
      _toast('Vote failed: $e');
    }
    if (mounted) setState(() {});
  }

  /// Votes from lists that have no feed controller (saved, search, profile).
  Future<void> _voteWithoutFeed(Post post, int score) async {
    final app = context.read<AppState>();
    final previous = post.voteState;
    final previousUp = post.upVotes;
    final previousDown = post.downVotes;
    if (previous == score) {
      post.voteState = 0;
      if (score == 1) post.upVotes--;
      if (score == -1) post.downVotes--;
      score = 0;
    } else {
      if (previous == 1) post.upVotes--;
      if (previous == -1) post.downVotes--;
      post.voteState = score;
      if (score == 1) post.upVotes++;
      if (score == -1) post.downVotes++;
    }
    setState(() {});
    try {
      await app.api.vote(post.id, score, feedId: post.feedId);
    } catch (_) {
      post.voteState = previous;
      post.upVotes = previousUp;
      post.downVotes = previousDown;
      rethrow;
    }
    await app.recordPostVote(post.id, score);
  }

  Future<void> _toggleSave() async {
    HapticFeedback.lightImpact();
    final app = context.read<AppState>();
    final next = !_saved;
    // Saving also waits for the server, so flip the bookmark up front.
    setState(() => _saved = next);
    try {
      await app.savePost(post, next);
    } catch (e) {
      if (mounted) setState(() => _saved = !next);
      _toast('Could not ${next ? 'save' : 'remove'} post: $e');
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: post.link));
    _toast('Link copied');
  }

  Future<void> _download() async {
    final mediaUrl = post.videoUrl ?? post.imageUrl;
    if (mediaUrl == null || mediaUrl.isEmpty) {
      _toast('No media to download');
      return;
    }
    _toast('Downloading…');
    try {
      await saveMediaToGallery(
        url: mediaUrl,
        name: post.id,
        isVideo: post.hasVideo,
      );
      _toast('Saved to gallery');
    } catch (e) {
      _toast('Download failed: $e');
    }
  }

  bool get _canBlock => (post.creator?.accountId ?? '').isNotEmpty;

  Future<void> _block() async {
    final app = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await confirmDestructiveAction(
      context,
      title: post.isAnonymous
          ? 'Block this user?'
          : 'Block @${post.creator?.handle}?',
      message: 'You will no longer see their posts and comments.',
      confirmLabel: 'Block',
    );
    if (!confirmed || !mounted) return;
    await app.blockUser(post);
    widget.onBlocked?.call();
    // The feed usually drops this card now, so do not depend on it.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('User blocked')));
  }

  Future<void> _deletePost() async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      _toast('Log in to delete posts');
      return;
    }
    final confirmed = await confirmDestructiveAction(
      context,
      title: 'Delete post?',
      message: 'This post and its comments will be permanently deleted. This cannot be undone.',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await app.deletePost(post);
      if (!mounted) return;
      widget.onDeleted?.call();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Post deleted')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not delete post: $e')));
    }
  }

  void _openProfile() {
    final creator = post.creator;
    if (post.isAnonymous || creator == null || !creator.hasProfile) return;
    FeedVideoPlayback.pauseAll();
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => ProfilePage(user: creator)),
    );
  }

  void _openTag(String tag) {
    if (tag.trim().isEmpty) return;
    FeedVideoPlayback.pauseAll();
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => TagFeedPage(tag: tag)));
  }

  /// Whether enough of a card or video is on screen to be looked at. One that
  /// is taller than the screen can never show most of itself, so filling most
  /// of the screen counts as well.
  bool _isOnScreen(VisibilityInfo info) {
    if (!mounted) return false;
    if (info.visibleFraction >= _lookedAtShare) return true;
    final screenHeight = MediaQuery.sizeOf(context).height;
    return info.visibleBounds.height >= screenHeight * _lookedAtShare;
  }

  void _onCardVisibility(VisibilityInfo info) {
    if (_seenReported) return;
    if (!_isOnScreen(info)) {
      _seenTimer?.cancel();
      _seenTimer = null;
      return;
    }
    _seenTimer ??= Timer(_dwell, () {
      _seenReported = true;
      unawaited(context.read<AppState>().recordSeen(post));
    });
  }

  void _onVideoVisibility(VisibilityInfo info) {
    if (!post.hasVideo) return;
    final visible = _isOnScreen(info);
    if (visible == _inlineVideoVisible) return;
    _inlineVideoVisible = visible;
    _autoplayPending = visible;

    // The post viewer shares this player's controller, so the feed being
    // covered by its route must not stop playback. The player is handed over
    // as-is and keeps running underneath the viewer.
    if (_routeOpen) return;

    if (visible) {
      _peeking = !_onTop;
      // build() starts the video as soon as autoplay is allowed.
      setState(() {});
      return;
    }
    _autoplayTimer?.cancel();
    _autoplayTimer = null;
    if (_pickedVideo == this) _pickedVideo = null;
    // The swipe was cancelled. This card never started its video, but the
    // viewer may have moved on to the same post and be playing it.
    if (_peeking) return;
    _videoKey.currentState?.pause();
  }

  void _scheduleAutoplay() {
    _autoplayTimer ??= Timer(_dwell, () {
      _autoplayTimer = null;
      // Whatever got in the way rebuilds the card once it is gone, which
      // schedules the video again if it is still waiting.
      if (!_autoplayPending || !_onTop || _routeOpen) return;
      if (!context.read<AppState>().feedCanAutoplay) return;
      final picked = _pickedVideo;
      if (picked != null && picked != this && picked._inlineVideoVisible) {
        _scheduleAutoplay();
        return;
      }
      _startInlineVideo();
    });
  }

  void _startInlineVideo() {
    _autoplayPending = false;
    if (_inlineVideoStarted) {
      _videoKey.currentState?.play();
      return;
    }
    setState(() => _inlineVideoStarted = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _inlineVideoVisible && !_routeOpen) {
        _videoKey.currentState?.play();
      }
    });
  }

  void _playInline() {
    HapticFeedback.lightImpact();
    final app = context.read<AppState>();
    if (app.settings.autoplayVideos) app.unlockVideoAutoplay();
    _pickedVideo = this;
    _inlineVideoVisible = true;
    _startInlineVideo();
  }

  /// Opens the post from its title: the media when the card shows any,
  /// otherwise straight to the comments.
  void _openPost() {
    final covered = post.nsfw && context.read<AppState>().settings.safeBrowsing;
    if ((post.hasImage || post.hasVideo) && !covered) {
      _openDetail();
    } else {
      _openComments();
    }
  }

  /// Opens the viewer at the media.
  Future<void> _openDetail() {
    // Still photos use a shared-element flight from the card to the viewer.
    // Videos keep the plain animated hand-off so the feed and viewer surfaces
    // stay mounted on the same live controller for the whole transition.
    final useMediaHero = post.hasImage && !post.hasVideo;
    return _openViewer(
      transition: useMediaHero
          ? PostDetailTransition.media
          : PostDetailTransition.standard,
      initiallyExpanded: !post.isPoll,
      heroTag: useMediaHero ? _mediaHeroTag : null,
    );
  }

  /// Opens the viewer at its comments stage. The media stays mounted but clipped
  /// away, so the usual swipes (down to split, up to media, left for the next
  /// post) reveal and control it exactly like the post viewer.
  Future<void> _openComments() => _openViewer(
    transition: PostDetailTransition.comments,
    initiallyComments: true,
  );

  Future<void> _openViewer({
    required PostDetailTransition transition,
    bool initiallyExpanded = false,
    bool initiallyComments = false,
    Object? heroTag,
  }) async {
    // A quick second tap must not stack another viewer on top of the first.
    if (_routeOpen) return;
    final app = context.read<AppState>();
    if (post.hasVideo && app.settings.autoplayVideos) {
      app.unlockVideoAutoplay();
    }
    if (post.hasVideo) _pickedVideo = this;
    _routeOpen = true;
    // Do not pause here: the viewer attaches to this player's live controller,
    // so the video keeps running frame-for-frame while the route changes. The
    // comments stage hides the video, so there the viewer pauses it itself and
    // resumes it once the media is visible again.
    final player = _videoKey.currentState;
    final wasPlaying = player?.isPlaying ?? false;
    final position = player?.position ?? Duration.zero;

    // Following the viewer can scroll this card out of the list, so the viewer
    // may not depend on it still being there.
    final card = widget;
    late final FeedFollower follower;
    final viewer = PostDetailRoute<void>(
      transition: transition,
      builder: (_) => PostDetailPage(
        post: card.post,
        siblings: card.siblings,
        loadMoreSiblings: card.loadMoreSiblings,
        onPostChanged: (shown) {
          follower.follow(shown);
          // The feed skips ahead to this post, so its card may never be on
          // screen for long enough to notice.
          if (card.trackSeen) unawaited(app.recordSeen(shown));
        },
        initiallyExpanded: initiallyExpanded,
        initiallyComments: initiallyComments,
        initialVideoPosition: position,
        heroTag: heroTag,
      ),
    );
    follower = FeedFollower(Scrollable.maybeOf(context), viewer);
    await Navigator.of(context).push(viewer);

    if (mounted) setState(() => _routeOpen = false);
    if (follower.hasMoved) {
      (follower.card?.state as _PostCardState?)?._takeOverVideo();
      return;
    }
    // The viewer may have been left in its comments-only stage, which pauses
    // the shared video. The feed card is visible again now, so continue the
    // video that was playing when the viewer was opened.
    if (mounted && wasPlaying && _inlineVideoVisible && post.hasVideo) {
      await _videoKey.currentState?.play();
    }
  }

  /// Plays on where the closing viewer, which was swiped to this post, leaves
  /// off. Waiting for the usual autoplay would load the video again.
  void _takeOverVideo() {
    final app = context.read<AppState>();
    if (!post.hasVideo || !app.feedCanAutoplay) return;
    if (post.nsfw && app.settings.safeBrowsing) return;
    _pickedVideo = this;
    _inlineVideoVisible = true;
    _startInlineVideo();
  }

  @override
  Widget build(BuildContext context) {
    final canAutoplay = context.select<AppState, bool>(
      (app) => app.feedCanAutoplay,
    );
    if (post.hasVideo) {
      _onTop = ModalRoute.isCurrentOf(context) ?? true;
      if (_onTop) _peeking = false;
      if (_autoplayPending && canAutoplay && _onTop && !_routeOpen) {
        _scheduleAutoplay();
      }
    }
    final actionsVersion = context.select<AppState, int>(
      (app) => app.settings.actionConfigVersion,
    );

    final theme = Theme.of(context);
    final card = Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(theme),
          if (post.title.isNotEmpty)
            InkWell(
              onTap: _openPost,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: Text(
                  post.title,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          _media(),
          if (post.isPoll) PollView(post: post),
          if (post.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
              child: TagWrap(tags: post.tags, onTap: _openTag),
            ),
          PostActionRow(
            post: post,
            saved: _saved,
            version: actionsVersion,
            onVote: _vote,
            onOpenComments: _openComments,
            onToggleSave: _toggleSave,
          ),
        ],
      ),
    );
    if (!widget.trackSeen) return card;
    return VisibilityDetector(
      key: _seenVisibilityKey,
      onVisibilityChanged: _onCardVisibility,
      child: card,
    );
  }

  Widget _header(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 0),
      child: Row(
        children: [
          InkWell(
            onTap: post.isAnonymous ? null : _openProfile,
            customBorder: const CircleBorder(),
            child: AppAvatar(user: post.creator, radius: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: post.isAnonymous ? null : _openProfile,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            post.isAnonymous
                                ? 'Anonymous'
                                : (post.creator?.handle ?? 'NeinGag'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (post.creator != null &&
                            !post.isAnonymous &&
                            post.creator!.isVerified)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.verified,
                              size: 13,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      post.timeAgo,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_horiz, color: theme.colorScheme.outline),
            onSelected: _onMenuSelected,
            itemBuilder: _menuItems,
          ),
        ],
      ),
    );
  }

  /// The post menu, shared by the "..." button and a long press on the media.
  List<PopupMenuEntry<String>> _menuItems(BuildContext context) {
    final app = context.read<AppState>();
    final canDelete = app.isLoggedIn && post.isOwnedBy(app.user);
    final danger = Theme.of(context).colorScheme.error;
    return [
      PopupMenuItem(
        value: 'save',
        child: Text(_saved ? 'Remove from saved' : 'Save post'),
      ),
      const PopupMenuItem(value: 'copy', child: Text('Copy link')),
      const PopupMenuItem(value: 'download', child: Text('Download media')),
      if (_canBlock)
        const PopupMenuItem(value: 'block', child: Text('Block user')),
      const PopupMenuItem(value: 'browser', child: Text('Open in browser')),
      if (canDelete) ...[
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: danger),
              const SizedBox(width: 10),
              Text('Delete post', style: TextStyle(color: danger)),
            ],
          ),
        ),
      ],
    ];
  }

  Future<void> _onMenuSelected(String value) async {
    switch (value) {
      case 'save':
        // The bookmark button may be off screen or turned off in Settings.
        _toast(_saved ? 'Removed from saved' : 'Post saved');
        await _toggleSave();
      case 'copy':
        await _copyLink();
      case 'download':
        await _download();
      case 'block':
        await _block();
      case 'browser':
        await launchUrl(
          Uri.parse(post.link),
          mode: LaunchMode.externalApplication,
        );
      case 'delete':
        await _deletePost();
    }
  }

  /// Opens the post menu under the finger, because the "..." button of a tall
  /// post is often scrolled away.
  Future<void> _openQuickActions(LongPressStartDetails details) async {
    HapticFeedback.mediumImpact();
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final value = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(details.globalPosition) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: _menuItems(context),
    );
    if (value != null && mounted) await _onMenuSelected(value);
  }

  Future<void> _turnOffSafeBrowsing() async {
    final app = context.read<AppState>();
    try {
      await app.setSafeBrowsing(false);
    } catch (e) {
      _toast('Could not turn off safe browsing: $e');
    }
  }

  Widget _media() {
    final safeBrowsing = context.select<AppState, bool>(
      (app) => app.settings.safeBrowsing,
    );
    final videoSound = context.select<AppState, bool>(
      (app) => app.settings.playVideoSound,
    );
    final soundLockedOff = context.select<AppState, bool>(
      (app) => app.settings.imagesOnlyFeed,
    );
    if (post.nsfw && safeBrowsing) {
      return SizedBox(
        height: 200,
        child: SensitivePostCover(onTurnOff: _turnOffSafeBrowsing),
      );
    }
    if (post.hasVideo) return _video(videoSound, soundLockedOff);
    if (!post.hasImage) return const SizedBox.shrink();
    return PostMediaHero(
      tag: _mediaHeroTag,
      post: post,
      child: GestureDetector(
        onTap: _openDetail,
        onLongPressStart: _openQuickActions,
        child: FeedPoster(
          imageUrl: post.imageUrl,
          aspectRatio: post.imageAspectRatio,
        ),
      ),
    );
  }

  /// The inline video. It keeps one shape whether the poster or the player is
  /// showing, so starting it never moves the feed.
  Widget _video(bool sound, bool soundLockedOff) {
    final ratio =
        post.videoAspectRatio ??
        post.imageAspectRatio ??
        _unknownVideoAspectRatio;
    return VisibilityDetector(
      key: _videoVisibilityKey,
      onVisibilityChanged: _onVideoVisibility,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openDetail,
        onLongPressStart: _inlineVideoStarted ? null : _openQuickActions,
        child: _inlineVideoStarted
            ? AspectRatio(
                aspectRatio: ratio,
                child: _inlinePlayer(sound, soundLockedOff),
              )
            : Stack(
                alignment: Alignment.center,
                children: [
                  FeedPoster(
                    imageUrl: post.imageUrl,
                    aspectRatio: ratio,
                    showRetry: false,
                  ),
                  _inlinePlayButton(),
                ],
              ),
      ),
    );
  }

  Widget _inlinePlayer(bool sound, bool soundLockedOff) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GagVideoPlayer(
          key: _videoKey,
          url: post.videoUrl!,
          autoPlay: false,
          soundEnabled: sound,
          onToggleSound: soundLockedOff
              ? null
              : () {
                  final app = context.read<AppState>();
                  app.setVideoSound(!app.settings.videoSound);
                },
          showControls: true,
          fallbackImageUrl: post.imageUrl,
          feedMode: true,
          // With its own tap handler the player opens the viewer from the
          // picture and keeps its play button for resuming in place.
          onTap: _openDetail,
        ),
        // Keeps clear of the controls: holding the seek bar is not a request
        // for the menu.
        Positioned.fill(
          bottom: _videoControlsHeight,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPressStart: _openQuickActions,
          ),
        ),
      ],
    );
  }

  /// Plays the video in the feed; everywhere around it opens the viewer.
  Widget _inlinePlayButton() {
    return Semantics(
      button: true,
      label: 'Play video',
      child: Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: _playInline,
          customBorder: const CircleBorder(),
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Icon(Icons.play_arrow, color: Colors.white, size: 44),
          ),
        ),
      ),
    );
  }
}
