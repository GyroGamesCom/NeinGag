import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../core/image_cache.dart';
import '../core/media_download.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'fullscreen_media_page.dart';
import 'media_player.dart';
import 'multi_tap_detector.dart';
import 'page_routes.dart';
import 'post_card/actions_row.dart';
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
    this.onVote,
    this.onBlocked,
    this.onDeleted,
    this.trackSeen = true,
  });

  final Post post;

  /// The list this card belongs to, used to open the next post when swiping
  /// left in the fullscreen viewer.
  final List<Post>? siblings;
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
  bool _revealNsfw = false;
  bool _seenReported = false;
  bool _inlineVideoStarted = false;
  bool _inlineVideoVisible = false;
  bool _routeOpen = false;
  bool _autoStartScheduled = false;

  Post get post => widget.post;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().db.isLocalSaved(post.id).then((v) {
      if (mounted) setState(() => _saved = v);
    });
  }

  Future<void> _vote(int score) async {
    final handler = widget.onVote;
    try {
      if (handler != null) {
        await handler(post, score);
      } else {
        final app = context.read<AppState>();
        final previous = post.voteState;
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
        await app.api.vote(post.id, score, feedId: post.feedId);
        await app.recordPostVote(post.id, score);
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Vote failed: $e')));
        setState(() {});
      }
    }
  }

  Future<void> _toggleSave() async {
    final app = context.read<AppState>();
    final next = !_saved;
    await app.savePost(post, next);
    if (mounted) setState(() => _saved = next);
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: post.link));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Link copied')));
    }
  }

  Future<void> _download() async {
    final mediaUrl = post.videoUrl ?? post.imageUrl;
    if (mediaUrl == null || mediaUrl.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No media to download')));
      return;
    }
    try {
      final isVideo = post.videoUrl != null && post.videoUrl!.isNotEmpty;
      await saveMediaToGallery(url: mediaUrl, name: post.id, isVideo: isVideo);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Saved to gallery')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Download failed: $e')));
      }
    }
  }

  Future<void> _block() async {
    final app = context.read<AppState>();
    await app.blockUser(post);
    widget.onBlocked?.call();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('User blocked')));
    }
  }

  Future<void> _deletePost() async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Log in to delete posts')));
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

  void _onVideoVisibility(VisibilityInfo info) {
    if (!post.hasVideo) return;
    final visible = info.visibleFraction >= 0.55;
    if (visible == _inlineVideoVisible) return;
    _inlineVideoVisible = visible;

    // The fullscreen viewer shares this player's controller, so the feed
    // being covered by its route must not stop playback. The player is handed
    // over as-is and keeps running underneath the viewer.
    if (_routeOpen) return;

    if (!visible) {
      _videoKey.currentState?.pause();
      return;
    }

    final app = context.read<AppState>();
    if (!app.feedCanAutoplay) return;

    if (!_inlineVideoStarted) {
      setState(() => _inlineVideoStarted = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _inlineVideoVisible && !_routeOpen) {
          _videoKey.currentState?.play();
        }
      });
    } else {
      _videoKey.currentState?.play();
    }
  }

  void _scheduleAutoStart() {
    if (_autoStartScheduled) return;
    _autoStartScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoStartScheduled = false;
      if (!mounted ||
          _inlineVideoStarted ||
          !_inlineVideoVisible ||
          _routeOpen) {
        return;
      }
      final app = context.read<AppState>();
      if (!app.feedCanAutoplay) return;
      setState(() => _inlineVideoStarted = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _inlineVideoVisible && !_routeOpen) {
          _videoKey.currentState?.play();
        }
      });
    });
  }

  void _playInline() {
    final app = context.read<AppState>();
    if (post.hasVideo && app.settings.autoplayVideos) {
      app.unlockVideoAutoplay();
    }
    _inlineVideoVisible = true;
    setState(() => _inlineVideoStarted = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _videoKey.currentState?.play();
    });
  }

  void _toggleInlineVideo() {
    if (!_inlineVideoStarted) {
      _playInline();
      return;
    }
    final player = _videoKey.currentState;
    if (player == null) {
      _playInline();
      return;
    }
    if (player.isPlaying) {
      player.pause();
    } else {
      player.play();
    }
  }

  Future<void> _openDetail() async {
    final app = context.read<AppState>();
    if (post.hasVideo && app.settings.autoplayVideos) {
      app.unlockVideoAutoplay();
    }
    _routeOpen = true;
    // Do not pause here: the viewer attaches to this player's live controller,
    // so the video keeps running frame-for-frame while the route changes.
    final player = _videoKey.currentState;
    final wasPlaying = player?.isPlaying ?? false;
    final position = player?.position ?? Duration.zero;

    // Still photos use a shared-element flight from the card to the viewer.
    // Videos keep the plain animated hand-off so the feed and viewer surfaces
    // stay mounted on the same live controller for the whole transition.
    final useMediaHero = post.hasImage && !post.hasVideo;
    await Navigator.of(context).push(
      PostDetailRoute<void>(
        transition: useMediaHero
            ? PostDetailTransition.media
            : PostDetailTransition.standard,
        builder: (_) => PostDetailPage(
          post: post,
          siblings: widget.siblings,
          initiallyExpanded: !post.isPoll,
          initialVideoPosition: position,
          heroTag: useMediaHero ? _mediaHeroTag : null,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _routeOpen = false);
    // The viewer may have been left in its comments-only stage, which pauses
    // the shared video. The feed card is visible again now, so continue the
    // video that was playing when the viewer was opened.
    if (wasPlaying && _inlineVideoVisible && post.hasVideo) {
      await _videoKey.currentState?.play();
    }
  }

  Future<void> _openFullscreen() async {
    final app = context.read<AppState>();
    if (post.hasVideo && app.settings.autoplayVideos) {
      app.unlockVideoAutoplay();
    }
    _routeOpen = true;
    final player = _videoKey.currentState;
    final wasPlaying = player?.isPlaying ?? false;
    var position = player?.position ?? Duration.zero;
    player?.pause();

    final mediaPosts = fullscreenMediaPosts(widget.siblings ?? <Post>[post]);
    if (!mediaPosts.any((p) => p.id == post.id)) {
      mediaPosts.insert(0, post);
    }
    final index = mediaPosts.indexWhere((p) => p.id == post.id);

    await Navigator.of(context).push(
      InstantPageRoute<void>(
        builder: (_) => FullscreenMediaPage(
          posts: mediaPosts,
          initialIndex: index < 0 ? 0 : index,
          showOverlay: app.settings.fullscreenOverlay,
          initialVideoPosition: position,
          onPositionChanged: post.hasVideo ? (value) => position = value : null,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _routeOpen = false);
    if (!_inlineVideoVisible || !post.hasVideo) return;
    // The fullscreen viewer used the same live controller, so playback only
    // needs to continue where it stopped; no seek back is required.
    if (wasPlaying) await _videoKey.currentState?.play();
  }

  Future<void> _openComments() async {
    final app = context.read<AppState>();
    if (post.hasVideo && app.settings.autoplayVideos) {
      app.unlockVideoAutoplay();
    }
    _routeOpen = true;
    // The viewer stays mounted on the same controller, so opening the comments
    // stage is just a layout change: no seek or reload. The viewer pauses a
    // playing video because the comments-only stage hides it and resumes it
    // once the media is visible again.
    final player = _videoKey.currentState;
    final wasPlaying = player?.isPlaying ?? false;
    final position = player?.position ?? Duration.zero;

    // Open the full viewer at its comments stage. The media stays mounted but
    // clipped away, so the usual swipes (down to split, up to media, left for
    // the next post) reveal and control it exactly like the post viewer.
    await Navigator.of(context).push(
      PostDetailRoute<void>(
        transition: PostDetailTransition.comments,
        builder: (_) => PostDetailPage(
          post: post,
          siblings: widget.siblings,
          initiallyComments: true,
          initialVideoPosition: position,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _routeOpen = false);
    // Popping the viewer while it is still comments-only makes the feed card
    // visible again; continue the video that was playing before it was hidden.
    if (wasPlaying && _inlineVideoVisible && post.hasVideo) {
      await _videoKey.currentState?.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final autoplayEnabled = context.select<AppState, bool>(
      (app) => app.settings.autoplayVideos,
    );
    final autoplayUnlocked = context.select<AppState, bool>(
      (app) => app.videoAutoplayUnlocked,
    );
    if (post.hasVideo && autoplayEnabled && autoplayUnlocked) {
      _scheduleAutoStart();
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
            Padding(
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
          _media(theme),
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
      onVisibilityChanged: (info) {
        if (!_seenReported && info.visibleFraction > 0.55) {
          _seenReported = true;
          unawaited(context.read<AppState>().recordSeen(post));
        }
      },
      child: card,
    );
  }

  Widget _header(ThemeData theme) {
    final app = context.read<AppState>();
    final canDelete = app.isLoggedIn && post.isOwnedBy(app.user);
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
            onSelected: (value) async {
              switch (value) {
                case 'save':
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
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'save',
                child: Text(_saved ? 'Remove from saved' : 'Save post'),
              ),
              const PopupMenuItem(value: 'copy', child: Text('Copy link')),
              const PopupMenuItem(
                value: 'download',
                child: Text('Download media'),
              ),
              const PopupMenuItem(value: 'block', child: Text('Block user')),
              const PopupMenuItem(
                value: 'browser',
                child: Text('Open in browser'),
              ),
              if (canDelete) ...[
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Delete post',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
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

  Widget _media(ThemeData theme) {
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
    if (post.nsfw && !_revealNsfw) {
      return InkWell(
        onTap: () => setState(() => _revealNsfw = true),
        child: Container(
          height: 180,
          width: double.infinity,
          color: theme.colorScheme.surfaceContainerHighest,
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.visibility_off_outlined, size: 36),
              SizedBox(height: 8),
              Text('NSFW — tap to reveal'),
            ],
          ),
        ),
      );
    }
    final image = post.imageUrl;
    final video = post.videoUrl;
    if (image == null && video == null) return const SizedBox.shrink();
    final doubleTapEnabled = context
        .read<AppState>()
        .settings
        .doubleTapFullscreen;

    if (video != null) {
      return VisibilityDetector(
        key: _videoVisibilityKey,
        onVisibilityChanged: _onVideoVisibility,
        child: MultiTapDetector(
          onTap: _openDetail,
          onDoubleTap: _toggleInlineVideo,
          child: _inlineVideoStarted
              ? AspectRatio(
                  aspectRatio: post.videoAspectRatio ?? 4 / 3,
                  child: GagVideoPlayer(
                    key: _videoKey,
                    url: video,
                    autoPlay: false,
                    soundEnabled: videoSound,
                    onToggleSound: soundLockedOff
                        ? null
                        : () {
                            final app = context.read<AppState>();
                            app.setVideoSound(!app.settings.videoSound);
                          },
                    showControls: true,
                    fallbackImageUrl: image,
                    feedMode: true,
                    interceptTaps: false,
                  ),
                )
              : Stack(
                  alignment: Alignment.center,
                  children: [_poster(image), _inlinePlayButton()],
                ),
        ),
      );
    }

    final imageViewer = MultiTapDetector(
      onTap: _openDetail,
      onDoubleTap: doubleTapEnabled ? _openFullscreen : null,
      child: _poster(image),
    );
    return PostMediaHero(tag: _mediaHeroTag, post: post, child: imageViewer);
  }

  Widget _poster(String? image) {
    if (image == null) return const SizedBox(height: 200);
    return CachedNetworkImage(
      cacheManager: AppImageCache.manager,
      imageUrl: image,
      width: double.infinity,
      fit: BoxFit.fitWidth,
      placeholder: (_, __) => const AspectRatio(
        aspectRatio: 4 / 3,
        child: Center(child: CircularProgressIndicator()),
      ),
      errorWidget: (_, __, ___) => const AspectRatio(
        aspectRatio: 4 / 3,
        child: Center(child: Icon(Icons.broken_image_outlined, size: 42)),
      ),
    );
  }

  Widget _inlinePlayButton() {
    return IgnorePointer(
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.black45,
          shape: BoxShape.circle,
        ),
        padding: const EdgeInsets.all(14),
        child: const Icon(Icons.play_arrow, color: Colors.white, size: 40),
      ),
    );
  }
}
