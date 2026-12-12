import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// A bounded disk cache for feed images and avatars. Keeping this small avoids
/// the app hoarding every image ever scrolled past, while still making
/// scrolling back through recent posts instant.
class AppImageCache {
  static const key = 'neingag_images';

  static final CacheManager manager = CacheManager(
    Config(key, stalePeriod: const Duration(days: 7), maxNrOfCacheObjects: 250),
  );
}
