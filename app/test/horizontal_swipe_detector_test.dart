import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/horizontal_swipe_detector.dart';

void main() {
  const targetKey = ValueKey('target');

  Widget build({
    required VoidCallback onSwipe,
    SwipeDirection direction = SwipeDirection.left,
    bool enabled = true,
    double ignoreBottomHeight = 0,
    double ignoreLeftEdge = 0,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: HorizontalSwipeDetector(
          direction: direction,
          enabled: enabled,
          ignoreBottomHeight: ignoreBottomHeight,
          ignoreLeftEdge: ignoreLeftEdge,
          onSwipe: onSwipe,
          child: const SizedBox.expand(key: targetKey),
        ),
      ),
    );
  }

  Offset center(WidgetTester tester) => tester.getCenter(find.byKey(targetKey));

  testWidgets('fires on a leftward swipe', (tester) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++));

    await tester.dragFrom(center(tester), const Offset(-140, 0));

    expect(count, 1);
  });

  testWidgets('fires on a rightward swipe when reversed', (tester) async {
    var count = 0;
    await tester.pumpWidget(
      build(direction: SwipeDirection.right, onSwipe: () => count++),
    );

    await tester.dragFrom(center(tester), const Offset(140, 0));

    expect(count, 1);
  });

  testWidgets('ignores swipes in the opposite direction', (tester) async {
    var lefts = 0;
    await tester.pumpWidget(build(onSwipe: () => lefts++));
    await tester.dragFrom(center(tester), const Offset(140, 0));
    expect(lefts, 0);

    var rights = 0;
    await tester.pumpWidget(
      build(direction: SwipeDirection.right, onSwipe: () => rights++),
    );
    await tester.dragFrom(center(tester), const Offset(-140, 0));
    expect(rights, 0);
  });

  testWidgets('fires on a deliberate short swipe', (tester) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++));

    await tester.dragFrom(center(tester), const Offset(-60, 0));

    expect(count, 1);
  });

  testWidgets('ignores swipes that are too short', (tester) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++));

    await tester.dragFrom(center(tester), const Offset(-20, 0));

    expect(count, 0);
  });

  testWidgets('ignores mostly vertical drags', (tester) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++));

    await tester.dragFrom(center(tester), const Offset(0, -140));
    await tester.dragFrom(center(tester), const Offset(-90, -90));

    expect(count, 0);
  });

  testWidgets('does nothing when disabled', (tester) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++, enabled: false));

    await tester.dragFrom(center(tester), const Offset(-140, 0));

    expect(count, 0);
  });

  testWidgets('fires once for each of several swipes in a row', (
    tester,
  ) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++));

    for (var i = 0; i < 3; i++) {
      await tester.dragFrom(center(tester), const Offset(-140, 0));
    }

    expect(count, 3);
  });

  testWidgets('a pinch does not swipe and does not break the next swipe', (
    tester,
  ) async {
    var count = 0;
    await tester.pumpWidget(build(onSwipe: () => count++));

    final first = await tester.startGesture(
      center(tester) - const Offset(40, 0),
    );
    final second = await tester.startGesture(
      center(tester) + const Offset(40, 0),
    );
    await first.moveBy(const Offset(-120, 0));
    await second.moveBy(const Offset(120, 0));
    await first.up();
    await second.up();

    expect(count, 0);

    await tester.dragFrom(center(tester), const Offset(-140, 0));

    expect(count, 1);
  });

  testWidgets('ignores swipes that start in the bottom controls', (
    tester,
  ) async {
    var count = 0;
    await tester.pumpWidget(
      build(onSwipe: () => count++, ignoreBottomHeight: 100),
    );

    final rect = tester.getRect(find.byKey(targetKey));
    await tester.dragFrom(
      Offset(rect.center.dx, rect.bottom - 20),
      const Offset(-140, 0),
    );

    expect(count, 0);

    await tester.dragFrom(
      Offset(rect.center.dx, rect.center.dy),
      const Offset(-140, 0),
    );

    expect(count, 1);
  });

  testWidgets('ignores swipes that start at the left edge', (tester) async {
    var count = 0;
    await tester.pumpWidget(
      build(
        direction: SwipeDirection.right,
        onSwipe: () => count++,
        ignoreLeftEdge: 24,
      ),
    );

    final rect = tester.getRect(find.byKey(targetKey));
    await tester.dragFrom(
      Offset(rect.left + 8, rect.center.dy),
      const Offset(140, 0),
    );

    expect(count, 0);

    await tester.dragFrom(
      Offset(rect.left + 100, rect.center.dy),
      const Offset(140, 0),
    );

    expect(count, 1);
  });
}
