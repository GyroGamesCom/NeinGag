import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/image_cache.dart';

/// A full-size picture on the viewer's black background, fitted to show all of
/// it.
class ViewerImage extends StatelessWidget {
  const ViewerImage({super.key, required this.url, this.previewUrl});

  final String url;

  /// A smaller version that is probably cached already. It is shown until the
  /// full picture has loaded, so opening it does not start with a black screen.
  final String? previewUrl;

  @override
  Widget build(BuildContext context) {
    final preview = previewUrl;
    return CachedNetworkImage(
      cacheManager: AppImageCache.manager,
      imageUrl: url,
      fit: BoxFit.contain,
      placeholder: (_, __) => Stack(
        fit: StackFit.expand,
        children: [
          if (preview != null && preview.isNotEmpty && preview != url)
            CachedNetworkImage(
              cacheManager: AppImageCache.manager,
              imageUrl: preview,
              fit: BoxFit.contain,
              fadeInDuration: Duration.zero,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          const Center(child: CircularProgressIndicator()),
        ],
      ),
      errorWidget: (_, __, ___) => const Icon(
        Icons.broken_image_outlined,
        color: Colors.white,
        size: 48,
      ),
    );
  }
}
