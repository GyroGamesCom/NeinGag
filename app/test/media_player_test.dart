import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/media_player.dart';

void main() {
  test('formats video times', () {
    expect(formatDuration(Duration.zero), '0:00');
    expect(formatDuration(const Duration(seconds: 5)), '0:05');
    expect(formatDuration(const Duration(minutes: 1, seconds: 23)), '1:23');
    expect(
      formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });
}
