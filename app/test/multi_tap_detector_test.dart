import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/multi_tap_detector.dart';

void main() {
  const gap = Duration(milliseconds: 80);
  const settle = Duration(milliseconds: 350);
  const targetKey = ValueKey('target');

  Widget buildTarget({
    VoidCallback? onTap,
    VoidCallback? onDoubleTap,
    VoidCallback? onTripleTap,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: MultiTapDetector(
            onTap: onTap,
            onDoubleTap: onDoubleTap,
            onTripleTap: onTripleTap,
            child: const SizedBox(key: targetKey, width: 120, height: 120),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester) =>
      tester.tap(find.byType(MultiTapDetector));

  testWidgets('fires a single tap after the timeout', (tester) async {
    var singles = 0;
    var doubles = 0;
    var triples = 0;
    await tester.pumpWidget(
      buildTarget(
        onTap: () => singles++,
        onDoubleTap: () => doubles++,
        onTripleTap: () => triples++,
      ),
    );

    await tap(tester);
    expect(singles, 0);
    await tester.pump(settle);
    expect(singles, 1);
    expect(doubles, 0);
    expect(triples, 0);
  });

  testWidgets('fires a double tap once the window closes', (tester) async {
    var singles = 0;
    var doubles = 0;
    var triples = 0;
    await tester.pumpWidget(
      buildTarget(
        onTap: () => singles++,
        onDoubleTap: () => doubles++,
        onTripleTap: () => triples++,
      ),
    );

    await tap(tester);
    await tester.pump(gap);
    await tap(tester);
    expect(doubles, 0);
    await tester.pump(settle);
    expect(doubles, 1);
    expect(singles, 0);
    expect(triples, 0);
  });

  testWidgets('fires a triple tap instead of a double tap', (tester) async {
    var singles = 0;
    var doubles = 0;
    var triples = 0;
    await tester.pumpWidget(
      buildTarget(
        onTap: () => singles++,
        onDoubleTap: () => doubles++,
        onTripleTap: () => triples++,
      ),
    );

    await tap(tester);
    await tester.pump(gap);
    await tap(tester);
    await tester.pump(gap);
    await tap(tester);
    expect(triples, 1);
    expect(singles, 0);
    expect(doubles, 0);

    await tester.pump(settle);
    expect(triples, 1);
    expect(singles, 0);
    expect(doubles, 0);
  });

  testWidgets('does not delay a double tap when no triple handler exists', (
    tester,
  ) async {
    var doubles = 0;
    await tester.pumpWidget(buildTarget(onDoubleTap: () => doubles++));

    await tap(tester);
    await tester.pump(gap);
    await tap(tester);
    expect(doubles, 1);
  });

  testWidgets('treats a fourth tap as the start of a new gesture', (
    tester,
  ) async {
    var singles = 0;
    var triples = 0;
    await tester.pumpWidget(
      buildTarget(onTap: () => singles++, onTripleTap: () => triples++),
    );

    await tap(tester);
    await tester.pump(gap);
    await tap(tester);
    await tester.pump(gap);
    await tap(tester);
    expect(triples, 1);

    await tester.pump(gap);
    await tap(tester);
    await tester.pump(settle);
    expect(singles, 1);
    expect(triples, 1);
  });
}
