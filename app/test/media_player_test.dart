import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/media_player.dart';

import 'fake_video_platform.dart';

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

  group('GagVideoPlayer', () {
    setUp(FakeVideoPlatform.install);

    GagVideoPlayerState player(WidgetTester tester) =>
        tester.state<GagVideoPlayerState>(find.byType(GagVideoPlayer));

    /// The big button over the picture, not the one in the controls.
    final playButton = find.byWidgetPredicate(
      (widget) =>
          widget is Icon &&
          widget.icon == Icons.play_arrow &&
          widget.size == 44,
    );

    Future<void> tearDownPlayer(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('a tap on the picture is reported at once in every state', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GagVideoPlayer(
              url: 'https://example.com/tap.mp4',
              autoPlay: false,
              onTap: () => taps++,
            ),
          ),
        ),
      );

      // Still loading.
      await tester.tapAt(const Offset(20, 20));
      expect(taps, 1);

      await tester.pump();
      await tester.pump();
      expect(playButton, findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      expect(taps, 2);
      expect(player(tester).isPlaying, isFalse);

      // The play button keeps playing in place.
      await tester.tap(playButton);
      await tester.pump();
      expect(taps, 2);
      expect(player(tester).isPlaying, isTrue);

      await tearDownPlayer(tester);
    });

    testWidgets('a surface builder gets everything above the controls', (
      tester,
    ) async {
      const surface = ValueKey('surface');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GagVideoPlayer(
              url: 'https://example.com/surface.mp4',
              autoPlay: false,
              surfaceBuilder: (_, picture, overlay) => Stack(
                key: surface,
                fit: StackFit.expand,
                children: [picture, overlay],
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byKey(surface)).height, 600);

      await tester.pump();
      await tester.pump();
      // The feed card counts on this height for its long-press area.
      expect(tester.getSize(find.byKey(surface)).height, 600 - 64);

      await tester.tapAt(const Offset(20, 20));
      expect(player(tester).isPlaying, isFalse);

      await tearDownPlayer(tester);
    });
  });
}
