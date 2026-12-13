import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

/// Gallery album that downloaded post and comment media is saved to.
const mediaDownloadAlbum = 'NeinGag';

/// Downloads the media at [url] and saves it to the system gallery.
///
/// Videos are streamed to a temporary file, because the gallery needs a real
/// file path with an extension, and the file is removed afterwards. Images and
/// GIFs are saved from their bytes so animated formats keep their frames.
///
/// [name] is the gallery file name without an extension. Throws when the
/// download fails, returns no data or the gallery rejects the media.
Future<void> saveMediaToGallery({
  required String url,
  required String name,
  bool isVideo = false,
}) async {
  if (isVideo) {
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/$name.mp4';
    try {
      await Dio().download(url, path);
      await Gal.putVideo(path, album: mediaDownloadAlbum);
    } finally {
      final file = File(path);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {
          // A leftover temporary file is harmless.
        }
      }
    }
    return;
  }

  final response = await Dio().get<List<int>>(
    url,
    options: Options(responseType: ResponseType.bytes),
  );
  final bytes = response.data;
  if (bytes == null || bytes.isEmpty) {
    throw StateError('The media download was empty');
  }
  await Gal.putImageBytes(
    Uint8List.fromList(bytes),
    album: mediaDownloadAlbum,
    name: name,
  );
}
