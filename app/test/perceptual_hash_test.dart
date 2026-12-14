import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/perceptual_hash.dart';

/// Builds a simple RGBA gradient image; [brightness] shifts every channel.
Uint8List gradientRgba(int width, int height, {int brightness = 0}) {
  final bytes = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      final v = (x * 255 ~/ width).clamp(0, 255);
      bytes[i] = (v + brightness).clamp(0, 255);
      bytes[i + 1] = (v + brightness).clamp(0, 255);
      bytes[i + 2] = (v + brightness).clamp(0, 255);
      bytes[i + 3] = 255;
    }
  }
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('hammingDistance64 counts differing bits including the sign bit', () {
    expect(hammingDistance64(0, 0), 0);
    expect(hammingDistance64(0, 1), 1);
    expect(hammingDistance64(0, -1), 64);
    expect(hammingDistance64(0x0F03E1AB0B4BCB8B, 0x0F03E1AB0B4BCB8B), 0);
  });

  test('isRepostFingerprint accepts the threshold and rejects above it', () {
    const base = 0x0F03E1AB0B4BCB8B;
    expect(isRepostFingerprint(base, base), isTrue);
    expect(isRepostFingerprint(base, base ^ 0x3FF), isTrue); // 10 bits
    expect(isRepostFingerprint(base, base ^ 0x7FF), isFalse); // 11 bits
    expect(isRepostFingerprint(base, base ^ 0xFFF), isFalse); // 12 bits
  });

  test('dHash64FromGray hashes horizontal gradients consistently', () {
    List<int> rising(int step) => [
      for (var y = 0; y < 8; y++)
        for (var x = 0; x < 9; x++) x * step,
    ];
    List<int> falling(int step) => [
      for (var y = 0; y < 8; y++)
        for (var x = 0; x < 9; x++) (8 - x) * step,
    ];
    final a = dHash64FromGray(rising(20));
    final b = dHash64FromGray(rising(30));
    expect(a, b);
    // Every row rises left to right (left > right is false), so all bits clear.
    expect(a, 0);
    // A falling gradient sets every bit.
    expect(dHash64FromGray(falling(20)), -1);

    final flat = dHash64FromGray(List<int>.filled(72, 128));
    expect(flat, 0);
  });

  test('dHash64FromRgba ignores size and brightness changes', () {
    final small = dHash64FromRgba(gradientRgba(32, 24), 32, 24);
    final large = dHash64FromRgba(gradientRgba(160, 120), 160, 120);
    final brighter = dHash64FromRgba(
      gradientRgba(160, 120, brightness: 20),
      160,
      120,
    );
    expect(hammingDistance64(small, large), 0);
    expect(hammingDistance64(small, brighter), lessThanOrEqualTo(3));
  });

  test('dHash64FromRgba handles zero-size input safely', () {
    expect(dHash64FromRgba(Uint8List(0), 0, 0), 0);
    expect(dHash64FromRgba(Uint8List(4), 10, 10), 0);
  });

  test('dHash64FromImageBytes decodes a PNG and rejects garbage', () async {
    // 16x16 grayscale horizontal gradient PNG.
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAQ0lEQVR4nGNgYGAQFBRU'
      'UlIyNjZ2cXEJDQ1NS0srLy/v6OiYOXPmqlWrdu/efebMmbt377579+7///8MoxpGNQxf'
      'DQAlY36QIw29FgAAAABJRU5ErkJggg==',
    );
    final hash = await dHash64FromImageBytes(png);
    expect(hash, isNotNull);
    expect(await dHash64FromImageBytes(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
