import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/post_fingerprinter.dart';
import 'package:neingag/models/models.dart';

class _HangingCacheManager implements CacheManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) => Completer<FileInfo?>().future;
}

class _FileCacheManager implements CacheManager {
  _FileCacheManager(this.file);

  final pfile.File file;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async => FileInfo(
    file,
    FileSource.Cache,
    DateTime.now().add(const Duration(days: 1)),
    key,
  );
}

Post _post(int id, String url) => Post.fromJson({
  'id': '$id',
  'title': 'Post $id',
  'url': 'https://9gag.com/gag/$id',
  'images': {
    'image460': {'url': url},
  },
});

void main() {
  // 1x1 transparent PNG.
  final pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    'YAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  test('fingerprint gives up when a cache lookup hangs', () async {
    final fingerprinter = ImagePostFingerprinter(
      cacheManager: _HangingCacheManager(),
      operationTimeout: const Duration(milliseconds: 20),
    );
    final post = _post(1, 'https://img-9gag-fun.9cache.com/photo/test.jpg');

    final stopwatch = Stopwatch()..start();
    final hash = await fingerprinter
        .fingerprint(post)
        .timeout(const Duration(seconds: 2));
    expect(hash, isNull);
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('fingerprint completes and is reused for the same thumbnail', () async {
    final dir = await Directory.systemTemp.createTemp('neingag-fp-');
    addTearDown(() => dir.delete(recursive: true));
    final file = LocalFileSystem().file('${dir.path}/thumb.png');
    await file.writeAsBytes(pngBytes);
    final fingerprinter = ImagePostFingerprinter(
      cacheManager: _FileCacheManager(file),
    );
    final post = _post(2, 'https://img-9gag-fun.9cache.com/photo/ok.png');

    final first = await fingerprinter
        .fingerprint(post)
        .timeout(const Duration(seconds: 2));
    expect(first, isNotNull);
    expect(fingerprinter.cached(post), first);

    final second = await fingerprinter
        .fingerprint(post)
        .timeout(const Duration(seconds: 2));
    expect(second, first);
  });
}
