import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'horizontal_swipe_detector.dart';
import 'media_player.dart';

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
    this.showOverlay = false,
    this.initialVideoPosition,
    this.onPositionChanged,
    this.onIndexChanged,
  });

  /// Posts shown by the viewer, in feed order. The current one is at
  /// [initialIndex]; swiping left advances to the next entry.
  final List<Post> posts;
  final int initialIndex;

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
  final TransformationController _transform = TransformationController();
  late final AnimationController _zoomBack = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
  );
  Animation<Matrix4>? _zoomAnimation;
  bool _initialZoomApplied = false;
  GlobalKey<GagVideoPlayerState> _videoKey = GlobalKey<GagVideoPlayerState>();
  late int _index;
  late final int _startIndex;

  Post? get _post => widget.posts.isEmpty
      ? null
      : widget.posts[_index.clamp(0, widget.posts.length - 1)];

  bool get _hasNext => _index < widget.posts.length - 1;

  @override
  void initState() {
    super.initState();
    _index = widget.posts.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.posts.length - 1);
    _startIndex = _index;
    _zoomBack.addListener(() {
      final animation = _zoomAnimation;
      if (animation != null) _transform.value = animation.value;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyInitialZoom());
  }

  @override
  void dispose() {
    _zoomBack.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _applyInitialZoom() {
    final post = _post;
    if (!mounted || _initialZoomApplied || post == null || !post.hasImage) {
      return;
    }
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) return;
    _initialZoomApplied = true;
    const scale = 1.3;
    final dx = -(size.width * (scale - 1)) / 2;
    final dy = -(size.height * (scale - 1)) / 2;
    _transform.value = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, dx)
      ..setEntry(1, 3, dy);
  }

  void _nextPost() {
    if (!_hasNext) return;
    // The previous post's video may share its live controller with a feed
    // card, so stop it explicitly before showing the next post.
    _videoKey.currentState?.pause();
    setState(() {
      _index++;
      _videoKey = GlobalKey<GagVideoPlayerState>();
      _initialZoomApplied = false;
      _transform.value = Matrix4.identity();
    });
    widget.onIndexChanged?.call(_index);
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyInitialZoom());
  }

  void _pop() => Navigator.of(context).maybePop();

  void _handleDoubleTap() {
    final scale = _transform.value.getMaxScaleOnAxis();
    if (scale <= 1.01) {
      _pop();
      return;
    }
    final begin = _transform.value.clone();
    _zoomAnimation = Matrix4Tween(
      begin: begin,
      end: Matrix4.identity(),
    ).animate(CurvedAnimation(parent: _zoomBack, curve: Curves.easeOut));
    _zoomBack.forward(from: 0).whenComplete(() {
      if (mounted) _pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppState>().settings;
    final post = _post;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: HorizontalSwipeDetector(
          direction: SwipeDirection.left,
          enabled: settings.swipeNextPost && post != null && _hasNext,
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
                            child: Text(
                              post.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (!post.hasVideo && post.hasImage)
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Text(
                                'Double-tap to zoom out',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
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
      return GagVideoPlayer(
        key: _videoKey,
        url: post.videoUrl!,
        autoPlay: true,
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
          onDoubleTap: _handleDoubleTap,
          child: InteractiveViewer(
            transformationController: _transform,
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
