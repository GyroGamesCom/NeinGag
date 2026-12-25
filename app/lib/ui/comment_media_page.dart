import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/settings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'media_player.dart';
import 'viewer/axis_drag.dart';
import 'viewer/interactive_pop_route.dart';
import 'viewer/media_dismiss.dart';
import 'viewer/viewer_chrome.dart';
import 'viewer/viewer_image.dart';
import 'viewer/zoomable_media.dart';

/// Opens [comment]'s image or video in the fullscreen viewer.
void openCommentMedia(BuildContext context, Comment comment) {
  Navigator.of(context, rootNavigator: true).push(_CommentMediaRoute(comment));
}

/// Fades the media in over the thread. Leaving it follows the finger, see
/// [InteractivePopRoute].
class _CommentMediaRoute extends PageRoute<void>
    with InteractivePopRoute<void> {
  _CommentMediaRoute(this.comment);

  final Comment comment;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 160);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => CommentMediaPage(comment: comment);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => InteractivePopTransition(
    route: this,
    animation: animation,
    builder: (context, animation, gesture, child) =>
        FadeTransition(opacity: animation, child: child),
    child: child,
  );
}

/// The picture attached to a comment, with GIF comments animated in place.
///
/// The still preview paints immediately; the animation is layered over it once
/// it downloads, so GIF comments start playing as they scroll into view
/// instead of waiting for a tap.
class CommentMediaImage extends StatelessWidget {
  const CommentMediaImage({
    super.key,
    required this.comment,
    this.fit = BoxFit.cover,
  });

  final Comment comment;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _preview(theme);
    final animated = comment.mediaAnimatedUrl;
    // Without a separate still, `mediaUrl` already points at the animation and
    // the preview plays it.
    if (animated.isEmpty || animated == comment.mediaUrl) return preview;
    return Stack(
      fit: StackFit.expand,
      children: [
        preview,
        CachedNetworkImage(
          cacheManager: AppImageCache.manager,
          imageUrl: animated,
          fit: fit,
          // The still preview is already on screen, so the animation can pop
          // in as soon as its first frame is ready.
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, __) => const SizedBox.shrink(),
          errorWidget: (_, __, ___) => const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _preview(ThemeData theme) {
    if (comment.mediaUrl.isEmpty) return const ColoredBox(color: Colors.black);
    return CachedNetworkImage(
      cacheManager: AppImageCache.manager,
      imageUrl: comment.mediaUrl,
      fit: fit,
      placeholder: (_, __) =>
          ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
      errorWidget: (_, __, ___) => ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: theme.colorScheme.outline,
            size: 28,
          ),
        ),
      ),
    );
  }
}

/// A tappable preview of the image or video attached to a comment.
///
/// GIFs play inline. Tapping opens [CommentMediaPage], where pictures can be
/// pinched to zoom and videos play full screen.
class CommentMediaThumbnail extends StatelessWidget {
  const CommentMediaThumbnail({
    super.key,
    required this.comment,
    this.maxWidth = 340,
    this.maxHeight = 260,
  });

  final Comment comment;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    if (!comment.hasMedia) return const SizedBox.shrink();
    final ratio = comment.mediaAspectRatio > 0
        ? comment.mediaAspectRatio.clamp(0.45, 2.6).toDouble()
        : 1.6;
    final videoOnly = comment.hasVideo && comment.mediaAnimatedUrl.isEmpty;
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openCommentMedia(context, comment),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: maxHeight,
            ),
            child: AspectRatio(
              aspectRatio: ratio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CommentMediaImage(comment: comment),
                  if (videoOnly)
                    const Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(
                            Icons.play_arrow,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  if (comment.mediaAnimatedUrl.isNotEmpty)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          child: Text(
                            'GIF',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fullscreen view of a comment's image or video.
///
/// It opens without anything over the media; a tap shows or hides the close
/// button and a video's controls. GIFs behave like videos.
///
/// The media zooms in place. Throwing it up or down, or a short swipe to the
/// right, returns to the comment it was opened from.
class CommentMediaPage extends StatefulWidget {
  const CommentMediaPage({super.key, required this.comment});

  final Comment comment;

  @override
  State<CommentMediaPage> createState() => _CommentMediaPageState();
}

class _CommentMediaPageState extends State<CommentMediaPage>
    with SingleTickerProviderStateMixin {
  final _videoKey = GlobalKey<GagVideoPlayerState>();
  late final MediaDismissController _dismiss = MediaDismissController(
    vsync: this,
    allowUpward: true,
  );
  bool _zoomed = false;

  /// Whether the close button and a video's controls are shown.
  late bool _chromeShown = _chromeShownByDefault;

  /// Whether a GIF without a video version is paused.
  bool _gifPaused = false;

  bool get _chromeShownByDefault =>
      context.read<AppState>().settings.fullscreenOverlay;

  String get _imageUrl {
    if (widget.comment.mediaAnimatedUrl.isNotEmpty) {
      return widget.comment.mediaAnimatedUrl;
    }
    if (widget.comment.mediaFullUrl.isNotEmpty) {
      return widget.comment.mediaFullUrl;
    }
    return widget.comment.mediaUrl;
  }

  @override
  void dispose() {
    _dismiss.dispose();
    super.dispose();
  }

  void _onZoomChanged(bool zoomed) => setState(() {
    _zoomed = zoomed;
    _chromeShown = !zoomed && _chromeShownByDefault;
  });

  void _toggleChrome() => setState(() => _chromeShown = !_chromeShown);

  void _toggleGif() => setState(() => _gifPaused = !_gifPaused);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppState>().settings;
    // The button stays on for screen readers.
    final chromeVisible =
        _chromeShown || MediaQuery.accessibleNavigationOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _dismiss,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        // Once the thread shows through, the status bar belongs to it again.
        value: dark || _dismiss.progress < 0.5
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: child!,
      ),
      child: MediaSwipeBackDetector(
        controller: _dismiss,
        canSwipe: () => !_zoomed,
        haptics: settings.gestureHaptics,
        child: AxisDragDetector(
          axis: Axis.vertical,
          canStart: (_) =>
              !_zoomed &&
              _dismiss.canStart(InteractivePopRoute.maybeOf(context)),
          onStart: (_, position) => _dismiss.start(
            context,
            position,
            haptics: settings.gestureHaptics,
          ),
          onUpdate: _dismiss.update,
          onEnd: _dismiss.end,
          onCancel: _dismiss.cancel,
          child: Scaffold(
            // The black behind the media fades while it is thrown away.
            backgroundColor: Colors.transparent,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedBuilder(
                  animation: _dismiss,
                  builder: (context, _) => ColoredBox(
                    color: Colors.black.withValues(
                      alpha: _dismiss.backdropOpacity,
                    ),
                  ),
                ),
                MediaDismissTransform(
                  controller: _dismiss,
                  // Most GIFs come with a video version, which can be paused
                  // and scrubbed.
                  child: widget.comment.hasVideo
                      ? _video(settings, chromeVisible)
                      : _image(settings),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
                    child: _fading(
                      IgnorePointer(
                        ignoring: !chromeVisible,
                        child: AnimatedOpacity(
                          opacity: chromeVisible ? 1 : 0,
                          duration: const Duration(milliseconds: 160),
                          child: _closeButton(),
                        ),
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

  Widget _fading(Widget child) {
    return AnimatedBuilder(
      animation: _dismiss,
      child: child,
      builder: (context, child) =>
          Opacity(opacity: _dismiss.chromeOpacity, child: child),
    );
  }

  Widget _closeButton() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close, color: Colors.white),
          tooltip: 'Close',
        ),
      ),
    );
  }

  Widget _image(SettingsStore settings) {
    final isGif = widget.comment.mediaAnimatedUrl.isNotEmpty;
    return Semantics(
      container: true,
      image: true,
      label: 'Comment image',
      child: ZoomableMedia(
        doubleTapToZoom: settings.doubleTapFullscreen,
        onDoubleTap: isGif ? _toggleGif : null,
        onTap: _toggleChrome,
        onZoomChanged: _onZoomChanged,
        overlay: _gifPaused ? PausedPlayButton(onTap: _toggleGif) : null,
        // Animated images stand still while tickers are off.
        child: TickerMode(
          enabled: !_gifPaused,
          child: ViewerImage(
            url: _imageUrl,
            previewUrl: widget.comment.mediaUrl,
          ),
        ),
      ),
    );
  }

  Widget _video(SettingsStore settings, bool chromeVisible) {
    final gif = widget.comment.mediaAnimatedUrl;
    // A GIF was already playing in the thread and carries on until the video is
    // ready.
    final fallback = gif.isNotEmpty ? gif : widget.comment.mediaUrl;
    return GagVideoPlayer(
      key: _videoKey,
      url: widget.comment.mediaVideoUrl,
      loop: gif.isNotEmpty,
      soundEnabled: settings.playVideoSound,
      onToggleSound: settings.imagesOnlyFeed
          ? null
          : () {
              final app = context.read<AppState>();
              app.setVideoSound(!app.settings.videoSound);
            },
      fallbackImageUrl: fallback.isEmpty ? null : fallback,
      // Pause a feed video that is still playing behind the thread.
      feedMode: true,
      backgroundColor: Colors.transparent,
      surfaceBuilder: (context, picture, overlay) => ZoomableMedia(
        onDoubleTap: () => _videoKey.currentState?.togglePlay(),
        onTap: _toggleChrome,
        onZoomChanged: _onZoomChanged,
        overlay: overlay,
        child: picture,
      ),
      controlsOverlap: kAlwaysCompleteAnimation,
      controlsBuilder: (context, controls) =>
          _fading(ViewerVideoControls(visible: chromeVisible, child: controls)),
    );
  }
}
