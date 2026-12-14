import 'dart:typed_data';
import 'dart:ui' as ui;

/// Largest Hamming distance (out of 64 bits) at which two [dHash64FromGray]
/// fingerprints are treated as the same image.
///
/// Measured on 9GAG thumbnails: identical, re-encoded and lightly watermarked
/// reposts scored 0-3 bits apart, while unrelated posts scored 18+ bits apart
/// (median ~32). Ten leaves room for JPEG/WebP recompression, brightness
/// tweaks and small overlays while staying far from unrelated images.
const int repostFingerprintMaxDistance = 10;

/// Whether [a] and [b] are close enough to be the same image.
bool isRepostFingerprint(
  int a,
  int b, {
  int maxDistance = repostFingerprintMaxDistance,
}) => hammingDistance64(a, b) <= maxDistance;

/// Number of bits that differ between two 64-bit hashes.
int hammingDistance64(int a, int b) {
  var x = a ^ b;
  var count = 0;
  while (x != 0) {
    x &= x - 1;
    count++;
  }
  return count;
}

/// 64-bit difference hash from a 9x8 grid of luminance values.
///
/// Each bit compares a sample with its right neighbour. Pixels are row-major
/// and values may be 0-255 or any ordered luminance scale.
int dHash64FromGray(List<int> gray) {
  assert(gray.length == 72, 'dHash needs a 9x8 gray grid');
  var hash = 0;
  for (var y = 0; y < 8; y++) {
    final row = y * 9;
    for (var x = 0; x < 8; x++) {
      hash = (hash << 1) | (gray[row + x] > gray[row + x + 1] ? 1 : 0);
    }
  }
  return hash;
}

/// 64-bit difference hash sampled from packed RGBA bytes.
///
/// [rgba] is row-major with 4 bytes per pixel, as produced by
/// `ImageByteFormat.rawRgba`. The image is resampled to a 9x8 luminance grid
/// with bilinear interpolation, so its aspect ratio does not need to be 9:8.
int dHash64FromRgba(Uint8List rgba, int width, int height) {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
    return 0;
  }
  final gray = List<int>.filled(72, 0);
  for (var gy = 0; gy < 8; gy++) {
    final sy = _sampleCoord(gy, 8, height);
    final y0 = sy.floor().clamp(0, height - 1).toInt();
    final y1 = (y0 + 1).clamp(0, height - 1).toInt();
    final wy = sy - y0;
    for (var gx = 0; gx < 9; gx++) {
      final sx = _sampleCoord(gx, 9, width);
      final x0 = sx.floor().clamp(0, width - 1).toInt();
      final x1 = (x0 + 1).clamp(0, width - 1).toInt();
      final wx = sx - x0;
      final top =
          _luma(rgba, width, x0, y0) * (1 - wx) +
          _luma(rgba, width, x1, y0) * wx;
      final bottom =
          _luma(rgba, width, x0, y1) * (1 - wx) +
          _luma(rgba, width, x1, y1) * wx;
      gray[gy * 9 + gx] = (top * (1 - wy) + bottom * wy).round();
    }
  }
  return dHash64FromGray(gray);
}

/// Decodes [bytes] at a small size and returns its 64-bit dHash, or null if
/// the image cannot be decoded.
Future<int?> dHash64FromImageBytes(Uint8List bytes) async {
  ui.Codec? codec;
  ui.Image? image;
  try {
    // Decoding at 64px wide keeps the grayscale resample accurate while
    // avoiding full-size bitmap allocation for every thumbnail.
    codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
    final frame = await codec.getNextFrame();
    image = frame.image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final rgba = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    return dHash64FromRgba(rgba, image.width, image.height);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

double _sampleCoord(int index, int cells, int size) {
  final coord = (index + 0.5) * size / cells - 0.5;
  return coord.clamp(0.0, (size - 1).toDouble());
}

int _luma(Uint8List rgba, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return (77 * rgba[i] + 150 * rgba[i + 1] + 29 * rgba[i + 2]) >> 8;
}
