import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'horizontal_swipe_detector.dart';
import 'media_player.dart';
import 'vertical_swipe_detector.dart';

/// The posts that can be shown in the fullscreen viewer (photos, videos and
/// GIFs). Text-only posts are skipped so a swipe never lands on blank media.
List<Post> fullscreenMediaPosts(List<Post> posts) => [
  for (final post in posts)
    if (post.hasImage || post.hasVideo) post,
];

/// Index of the next post after [from] that has media, or null at the end.
int? nextMediaPostIndex(List<Post> posts, int from) {
  for (var i = from + 1; i < posts.length; i++) {
    final post = posts[i];
    if (post.hasImage || post.hasVideo) return i;
  }
  return null;
}

class FullscreenMediaPage extends StatefulWidget {
  const FullscreenMediaPage({
    super.key,
    required this.posts,
    this.initialIndex = 0,
    this.initialScale,
    this.showOverlay = false,
    this.initialVideoPosition,
    this.onPositionChanged,
    this.onIndexChanged,
  });

  /// Fullscreen photos open slightly enlarged so the picture feels edge to
  /// edge. Anything beyond this scale is the user zooming in on the picture.
  static const double restingPhotoScale = 1.3;

  /// Scale a double-tap zooms to from the resting photo scale. Tapping again
  /// returns to [restingPhotoScale], so the viewer stays open while zoomed.
  static const double zoomedPhotoScale = 2.6;

  /// Posts shown by the viewer, in feed order. The current one is at
  /// [initialIndex]; swiping left advances to the next entry.
  final List<Post> posts;
  final int initialIndex;

  /// Optional starting zoom for the first photo. Defaults to
  /// [restingPhotoScale]; use [zoomedPhotoScale] to open already zoomed in.
  final double? initialScale;

  /// Shows the top back/title overlay. Off by default for an unobstructed view.
  final bool showOverlay;
  final Duration? initialVideoPosition;
  final ValueChanged<Duration>? onPositionChanged;

  /// Called after a swipe moved the viewer to another post.
  final ValueChanged<int>? onIndexChanged;

  @override
  State<FullscreenMediaPage> createState() => _FullscreenMediaPageState();
}

class _FullscreenMediaPageState extends State<FullscreenMediaPage>
    with SingleTickerProviderStateMixin {
  static const _photoRestingScale = FullscreenMediaPage.restingPhotoScale;
  static const _photoZoomedScale = FullscreenMediaPage.zoomedPhotoScale;
  static const _zoomTolerance = 0.05;

  final TransformationController _transform = TransformationController();
  late final AnimationController _zoomAnimationController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
  );
  Animation<Matrix4>? _zoomAnimation;
  Offset? _doubleTapPosition;
  bool _initialZoomApplied = false;

  /// Set while the picture is zoomed in beyond [_restingScale]. A left swipe
  /// then belongs to panning the picture, not to changing the post.
  bool _swipeBlockedByZoom = false;

  /// Panning is available whenever the picture is enlarged beyond fit screen,
  /// including the resting 1.3× fullscreen scale.
  bool _panEnabled = false;
  GlobalKey<GagVideoPlayerState> _videoKey = GlobalKey<GagVideoPlayerState>();
  late int _index;
  late final int _startIndex;

  Post? get _post => widget.posts.isEmpty
      ? null
      : widget.posts[_index.clamp(0, widget.posts.length - 1)];

  bool get _hasNext => _index < widget.posts.length - 1;

  /// The scale the current post rests at: photos open at
  /// [_photoRestingScale], videos are never transformed.
  double get _restingScale =>
      (_post?.hasImage ?? false) ? _photoRestingScale : 1.0;

  bool get _isZoomedIn =>
      _transform.value.getMaxScaleOnAxis() > _restingScale + _zoomTolerance;

  @override
  void initState() {
    super.initState();
    _index = widget.posts.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.posts.length - 1);
    _startIndex = _index;
    _transform.addListener(_onTransformChanged);
    _zoomAnimationController.addListener(() {
      final animation = _zoomAnimation;
      if (animation != null) _transform.value = animation.value;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyInitialZoom());
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransformChanged);
    _zoomAnimationController.dispose();
    _transform.dispose();
    super.dispose();
  }

  /// Keeps the swipe gate and panning in sync with pinch zooming. The
  /// transform changes on every pan as well, so only a change of the
  /// zoomed-in or pannable state rebuilds.
  void _onTransformChanged() {
    final blocked = _isZoomedIn;
    final panEnabled = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (blocked == _swipeBlockedByZoom && panEnabled == _panEnabled) return;
    setState(() {
      _swipeBlockedByZoom = blocked;
      _panEnabled = panEnabled;
    });
  }

  void _applyInitialZoom() {
    final post = _post;
    if (!mounted || _initialZoomApplied || post == null || !post.hasImage) {
      return;
    }
    if (MediaQuery.sizeOf(context).isEmpty) return;
    _initialZoomApplied = true;
    _transform.value = _centeredZoomMatrix(
      widget.initialScale ?? _photoRestingScale,
    );
  }

  Matrix4 _centeredZoomMatrix(double scale) {
    final size = MediaQuery.sizeOf(context);
    final dx = -(size.width * (scale - 1)) / 2;
    final dy = -(size.height * (scale - 1)) / 2;
    return Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, dx)
      ..setEntry(1, 3, dy);
  }

  /// Builds the transform for [targetScale] while keeping [focal] at the same
  /// point on screen, so a double-tap zooms into the spot the user tapped.
  Matrix4 _zoomMatrixAround(double targetScale, Offset focal) {
    final current = _transform.value;
    final currentScale = current.getMaxScaleOnAxis();
    if (currentScale <= 0) return _centeredZoomMatrix(targetScale);
    final ratio = targetScale / currentScale;
    final translation = current.getTranslation();
    final dx = focal.dx * (1 - ratio) + translation.x * ratio;
    final dy = focal.dy * (1 - ratio) + translation.y * ratio;
    return Matrix4.identity()
      ..setEntry(0, 0, targetScale)
      ..setEntry(1, 1, targetScale)
      ..setEntry(0, 3, dx)
      ..setEntry(1, 3, dy);
  }

  void _animateZoomTo(Matrix4 target) {
    _zoomAnimation = Matrix4Tween(begin: _transform.value.clone(), end: target)
        .animate(
          CurvedAnimation(
            parent: _zoomAnimationController,
            curve: Curves.easeOut,
          ),
        );
    _zoomAnimationController.forward(from: 0);
  }

  void _nextPost() {
    if (!_hasNext || _isZoomedIn) return;
    // The previous post's video may share its live controller with a feed
    // card, so stop it explicitly before showing the next post.
    _videoKey.currentState?.pause();
    _zoomAnimationController.stop();
    setState(() {
      _index++;
      _videoKey = GlobalKey<GagVideoPlayerState>();
      _initialZoomApplied = false;
      _swipeBlockedByZoom = false;
      _panEnabled = false;
      _transform.value = Matrix4.identity();
    });
    widget.onIndexChanged?.call(_index);
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyInitialZoom());
  }

  void _pop() => Navigator.of(context).maybePop();

  void _handleDoubleTap() {
    final focal = _doubleTapPosition;
    _doubleTapPosition = null;
    final scale = _transform.value.getMaxScaleOnAxis();
    if (scale > _restingScale + _zoomTolerance) {
      // Double-tapping a zoomed photo steps back to the resting scale instead
      // of leaving the viewer.
      _animateZoomTo(_centeredZoomMatrix(_restingScale));
      return;
    }
    final size = MediaQuery.sizeOf(context);
    final point = focal ?? Offset(size.width / 2, size.height / 2);
    _animateZoomTo(_zoomMatrixAround(_photoZoomedScale, point));
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppState>().settings;
    final post = _post;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: VerticalSwipeDetector(
          enabled: post != null && !_swipeBlockedByZoom,
          ignoreBottomHeight: post?.hasVideo == true ? 120 : 0,
          onSwipeDown: _pop,
          child: HorizontalSwipeDetector(
            direction: SwipeDirection.right,
            enabled: post != null && !_swipeBlockedByZoom,
            ignoreLeftEdge: 24,
            ignoreBottomHeight: post?.hasVideo == true ? 120 : 0,
            onSwipe: _pop,
            child: HorizontalSwipeDetector(
              direction: SwipeDirection.left,
              enabled:
                  settings.swipeNextPost &&
                  post != null &&
                  _hasNext &&
                  !_swipeBlockedByZoom,
              ignoreLeftEdge: 24,
              ignoreBottomHeight: post?.hasVideo == true ? 120 : 0,
              onSwipe: _nextPost,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _media(post),
                  if (widget.showOverlay && post != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              IconButton(
                                onPressed: _pop,
                                icon: const Icon(
                                  Icons.arrow_back,
                                  color: Colors.white,
                                ),
                                tooltip: 'Back',
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    top: 13,
                                    right: 12,
                                    bottom: 10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        post.title,
                                        softWrap: true,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          height: 1.3,
                                        ),
                                      ),
                                      if (!post.hasVideo && post.hasImage) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          _isZoomedIn
                                              ? 'Double-tap to zoom out'
                                              : 'Double-tap to zoom in',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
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

  Widget _media(Post? post) {
    if (post == null) {
      return const Center(
        child: Icon(Icons.hide_image_outlined, color: Colors.white, size: 48),
      );
    }
    if (post.hasVideo) {
      final isStart = _index == _startIndex;
      final settings = context.watch<AppState>().settings;
      return GagVideoPlayer(
        key: _videoKey,
        url: post.videoUrl!,
        autoPlay: true,
        soundEnabled: settings.playVideoSound,
        onToggleSound: settings.imagesOnlyFeed
            ? null
            : () {
                final app = context.read<AppState>();
                app.setVideoSound(!app.settings.videoSound);
              },
        fallbackImageUrl: post.imageUrl,
        initialPosition: isStart ? widget.initialVideoPosition : null,
        onPositionChanged: isStart ? widget.onPositionChanged : null,
        onDoubleTap: _pop,
        safeBottom: true,
      );
    }
    if (post.hasImage) {
      return Semantics(
        image: true,
        label: post.title.isNotEmpty ? post.title : 'Post image',
        child: GestureDetector(
          onDoubleTapDown: (details) =>
              _doubleTapPosition = details.localPosition,
          onDoubleTap: _handleDoubleTap,
          child: InteractiveViewer(
            transformationController: _transform,
            panEnabled: _panEnabled,
            minScale: 1,
            maxScale: 5,
            boundaryMargin: const EdgeInsets.all(80),
            child: Center(
              child: CachedNetworkImage(
                key: ValueKey('fullscreen-image-${post.id}'),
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
          ),
        ),
      );
    }
    return const Center(
      child: Icon(Icons.hide_image_outlined, color: Colors.white, size: 48),
    );
  }
}
