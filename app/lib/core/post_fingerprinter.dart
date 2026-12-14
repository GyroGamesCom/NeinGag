import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../models/models.dart';
import 'image_cache.dart';
import 'log.dart';
import 'perceptual_hash.dart';

/// Computes perceptual fingerprints for post thumbnails.
///
/// Implementations must be safe to call concurrently for the same post.
abstract interface class PostFingerprinter {
  /// The fingerprint already computed for [post] this session, if any.
  int? cached(Post post);

  /// Computes the fingerprint of [post]'s thumbnail, or null when the post has
  /// no image or the image cannot be loaded. Failures are not cached.
  Future<int?> fingerprint(Post post);
}

/// Fingerprints thumbnails through the same disk cache that displays them.
class ImagePostFingerprinter implements PostFingerprinter {
  ImagePostFingerprinter({CacheManager? cacheManager})
    : _cacheManager = cacheManager ?? AppImageCache.manager;

  final CacheManager _cacheManager;
  final LinkedHashMap<String, int> _cache = LinkedHashMap();
  final Map<String, Future<int?>> _inFlight = {};

  static const int _maxCached = 400;
  static const Duration _downloadTimeout = Duration(seconds: 5);

  static String? _imageUrl(Post post) {
    final image = post.imageUrl;
    if (image != null && image.isNotEmpty) return image;
    final poster = post.posterUrl;
    if (poster != null && poster.isNotEmpty) return poster;
    return null;
  }

  @override
  int? cached(Post post) {
    final url = _imageUrl(post);
    if (url == null) return null;
    return _cache[url];
  }

  @override
  Future<int?> fingerprint(Post post) {
    final url = _imageUrl(post);
    if (url == null) return Future.value(null);
    final cachedHash = _cache.remove(url);
    if (cachedHash != null) {
      // Re-insert to keep the entry at the most-recently-used end.
      _cache[url] = cachedHash;
      return Future.value(cachedHash);
    }
    final running = _inFlight[url];
    if (running != null) return running;
    final future = _compute(url).whenComplete(() => _inFlight.remove(url));
    _inFlight[url] = future;
    return future;
  }

  Future<int?> _compute(String url) async {
    try {
      final bytes = await _loadBytes(url);
      if (bytes == null) return null;
      final hash = await dHash64FromImageBytes(bytes);
      if (hash == null) return null;
      if (_cache.length >= _maxCached && !_cache.containsKey(url)) {
        _cache.remove(_cache.keys.first);
      }
      _cache[url] = hash;
      return hash;
    } catch (e) {
      logError('Could not fingerprint thumbnail: $e');
      return null;
    }
  }

  Future<Uint8List?> _loadBytes(String url) async {
    try {
      final info = await _cacheManager.getFileFromCache(url);
      final file =
          info?.file ??
          await _cacheManager.getSingleFile(url).timeout(_downloadTimeout);
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }
}
