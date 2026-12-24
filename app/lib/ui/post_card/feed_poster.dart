import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/image_cache.dart';

/// The still picture on a feed card: a photo, or the poster of a video that
/// has not been started.
///
/// With a known [aspectRatio] the picture's space is reserved from the first
/// frame, so nothing below it moves when the picture arrives or fails. Without
/// one the height is only known once the picture has loaded.
class FeedPoster extends StatefulWidget {
  const FeedPoster({
    super.key,
    required this.imageUrl,
    required this.aspectRatio,
    this.showRetry = true,
  });

  final String? imageUrl;

  /// Width / height ratio to reserve, or null when it is unknown.
  final double? aspectRatio;

  /// Offers to load a failed picture again. Off for video posters, whose play
  /// button already sits in the same place.
  final bool showRetry;

  @override
  State<FeedPoster> createState() => _FeedPosterState();
}

class _FeedPosterState extends State<FeedPoster> {
  static const _unknownAspectRatio = 4 / 3;

  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl;
    final ratio = widget.aspectRatio;
    if (url == null || url.isEmpty) return _block(ratio);

    final picture = CachedNetworkImage(
      // A failed picture only loads again in a new widget.
      key: ValueKey(_attempt),
      cacheManager: AppImageCache.manager,
      imageUrl: url,
      width: double.infinity,
      // The reserved box has the picture's own shape, so nothing is cut off or
      // left over. If the metadata was wrong, `contain` still shows all of it.
      fit: ratio == null ? BoxFit.fitWidth : BoxFit.contain,
      fadeInDuration: const Duration(milliseconds: 160),
      fadeOutDuration: Duration.zero,
      placeholder: (_, __) => _block(ratio),
      errorWidget: (_, __, ___) => _block(ratio, child: _retry()),
    );
    // The block stays behind the picture, so it fades in from the placeholder
    // colour instead of flashing the card through.
    return ratio == null ? picture : _block(ratio, child: picture);
  }

  /// The calm surface shown until there is a picture.
  Widget _block(double? ratio, {Widget? child}) {
    return AspectRatio(
      aspectRatio: ratio ?? _unknownAspectRatio,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: child,
      ),
    );
  }

  Widget? _retry() {
    if (!widget.showRetry) return null;
    return Center(
      child: TextButton.icon(
        onPressed: () => setState(() => _attempt++),
        icon: const Icon(Icons.broken_image_outlined),
        label: const Text('Tap to retry'),
      ),
    );
  }
}
