import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/viewer/next_post_pager.dart';

void main() {
  const current = ValueKey('current');
  late int moves;

  setUp(() => moves = 0);

  Future<void> pumpPager(
    WidgetTester tester, {
    bool enabled = true,
    Widget? next = const Text('next'),
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: NextPostPager(
          enabled: () => enabled,
          next: next,
          onNext: () => moves++,
          child: const SizedBox.expand(key: current),
        ),
      ),
    );
  }

  double offset(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(current)).dx;

  testWidgets('the media follows the finger and the next one comes in', (
    tester,
  ) async {
    await pumpPager(tester);
    expect(find.text('next'), findsNothing);

    final finger = await tester.startGesture(const Offset(700, 300));
    await finger.moveBy(const Offset(-20, 0));
    await finger.moveBy(const Offset(-90, 0));
    await tester.pump();
    expect(offset(tester), -90);
    expect(find.text('next'), findsOneWidget);
    expect(moves, 0);

    // A little further it moves on with the finger still down, once.
    await finger.moveBy(const Offset(-15, 0));
    await tester.pumpAndSettle();
    expect(moves, 1);
    expect(offset(tester), 0);
    await finger.moveBy(const Offset(-200, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(moves, 1);
    expect(offset(tester), 0);
  });

  testWidgets('a short drag springs back', (tester) async {
    await pumpPager(tester);

    await tester.dragFrom(const Offset(700, 300), const Offset(-110, 0));
    await tester.pumpAndSettle();

    expect(moves, 0);
    expect(offset(tester), 0);
  });

  testWidgets('a quick flick is enough', (tester) async {
    await pumpPager(tester);

    await tester.flingFrom(const Offset(700, 300), const Offset(-90, 0), 1000);
    await tester.pumpAndSettle();

    expect(moves, 1);
  });

  testWidgets('a slow or tiny flick is not', (tester) async {
    await pumpPager(tester);

    await tester.flingFrom(const Offset(700, 300), const Offset(-90, 0), 500);
    await tester.pumpAndSettle();
    await tester.flingFrom(const Offset(700, 300), const Offset(-50, 0), 1000);
    await tester.pumpAndSettle();

    expect(moves, 0);
    expect(offset(tester), 0);
  });

  testWidgets('the last post only gives a little', (tester) async {
    await pumpPager(tester, next: null);

    final finger = await tester.startGesture(const Offset(700, 300));
    await finger.moveBy(const Offset(-20, 0));
    await finger.moveBy(const Offset(-400, 0));
    await tester.pump();
    expect(offset(tester), inExclusiveRange(-200, 0));

    await finger.up();
    await tester.pumpAndSettle();
    expect(moves, 0);
    expect(offset(tester), 0);
  });

  testWidgets('does nothing while disabled', (tester) async {
    await pumpPager(tester, enabled: false);

    await tester.dragFrom(const Offset(700, 300), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(moves, 0);
  });
}
