import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'media_player.dart';

/// Opens [comment]'s image or video in the fullscreen viewer.
void openCommentMedia(BuildContext context, Comment comment) {
  Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 140),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (_, __, ___) => CommentMediaPage(comment: comment),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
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

/// Fullscreen, pinch-to-zoom view of a comment's image.
///
/// Swiping down while the image is not zoomed dismisses the page and returns
/// to the comment it was opened from.
class CommentMediaPage extends StatefulWidget {
  const CommentMediaPage({super.key, required this.comment});

  final Comment comment;

  @override
  State<CommentMediaPage> createState() => _CommentMediaPageState();
}

class _CommentMediaPageState extends State<CommentMediaPage> {
  final _transform = TransformationController();
  final _pointers = <int>{};
  double _dragStartY = 0;
  double _dragDy = 0;
  bool _trackingDrag = false;

  String get _imageUrl {
    if (widget.comment.mediaAnimatedUrl.isNotEmpty) {
      return widget.comment.mediaAnimatedUrl;
    }
    if (widget.comment.mediaFullUrl.isNotEmpty) {
      return widget.comment.mediaFullUrl;
    }
    return widget.comment.mediaUrl;
  }

  double get _scale => _transform.value.getMaxScaleOnAxis();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointers.add(event.pointer);
    if (_pointers.length == 1) {
      _dragStartY = event.position.dy;
      _trackingDrag = _scale <= 1.01;
    } else {
      // A pinch started, so the vertical movement belongs to the zoom.
      _trackingDrag = false;
    }
    if (_dragDy != 0) setState(() => _dragDy = 0);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_trackingDrag || _pointers.length != 1) return;
    final dy = event.position.dy - _dragStartY;
    final next = dy > 0 ? dy : 0.0;
    if (next == _dragDy) return;
    setState(() => _dragDy = next);
  }

  void _finishDrag({bool allowDismiss = true}) {
    final dismiss = allowDismiss && _trackingDrag && _dragDy > 96;
    _trackingDrag = false;
    if (dismiss) {
      Navigator.of(context).maybePop();
    } else if (_dragDy != 0) {
      setState(() => _dragDy = 0);
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty) _finishDrag();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty) _finishDrag(allowDismiss: false);
  }

  void _handleDoubleTap() {
    if (_scale > 1.01) {
      _transform.value = Matrix4.identity();
      return;
    }
    final size = MediaQuery.sizeOf(context);
    const scale = 2.5;
    final dx = -(size.width * (scale - 1)) / 2;
    final dy = -(size.height * (scale - 1)) / 2;
    _transform.value = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, dx)
      ..setEntry(1, 3, dy);
  }

  Widget _buildVideo(BuildContext context) {
    final fallback = widget.comment.mediaUrl;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            GagVideoPlayer(
              url: widget.comment.mediaVideoUrl,
              autoPlay: true,
              soundEnabled: context.watch<AppState>().settings.playVideoSound,
              onToggleSound: context.watch<AppState>().settings.imagesOnlyFeed
                  ? null
                  : () {
                      final app = context.read<AppState>();
                      app.setVideoSound(!app.settings.videoSound);
                    },
              fallbackImageUrl: fallback.isEmpty ? null : fallback,
              safeBottom: true,
              // Pause a feed video that is still playing behind the thread.
              feedMode: true,
            ),
            Positioned(
              top: 0,
              left: 0,
              child: SafeArea(
                child: Padding(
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
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.comment.hasVideo && widget.comment.mediaAnimatedUrl.isEmpty) {
      return _buildVideo(context);
    }
    final height = MediaQuery.sizeOf(context).height;
    final progress = (_dragDy / 320).clamp(0.0, 1.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Colors.black.withValues(alpha: 1 - progress * 0.75),
              ),
              AnimatedSlide(
                offset: Offset(0, height == 0 ? 0 : _dragDy / height),
                duration: _trackingDrag
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: GestureDetector(
                  onDoubleTap: _handleDoubleTap,
                  child: InteractiveViewer(
                    transformationController: _transform,
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: CachedNetworkImage(
                        cacheManager: AppImageCache.manager,
                        imageUrl: _imageUrl,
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
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                child: SafeArea(
                  child: Padding(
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
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: SafeArea(
                  top: false,
                  child: IgnorePointer(
                    child: Text(
                      'Swipe down to close',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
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
