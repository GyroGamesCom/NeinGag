import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/viewer/stage_scroll.dart';

void main() {
  late List<double> offers;
  late double Function(ScrollMetrics metrics, double offset) consume;
  late bool engaged;

  setUp(() {
    offers = [];
    engaged = false;
    consume = (_, offset) => offset;
  });

  Future<ScrollController> pumpList(WidgetTester tester, int rows) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ScrollConfiguration(
          behavior: StageScrollBehavior(
            StageScrollLink(
              consume: (metrics, offset) {
                offers.add(offset);
                return consume(metrics, offset);
              },
              isEngaged: () => engaged,
            ),
          ),
          child: ListView.builder(
            controller: controller,
            itemCount: rows,
            itemExtent: 100,
            itemBuilder: (_, index) => Text('row $index'),
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('a list too short to scroll still offers its drags', (
    tester,
  ) async {
    await pumpList(tester, 1);

    await tester.dragFrom(const Offset(400, 50), const Offset(0, 80));
    await tester.pumpAndSettle();

    // The test splits the drag at the touch slop; every pixel is offered once.
    expect(offers, [20.0, 60.0]);
  });

  testWidgets('the list scrolls by what the container leaves', (tester) async {
    final controller = await pumpList(tester, 50);
    consume = (_, offset) => offset + 30;

    await tester.dragFrom(const Offset(400, 500), const Offset(0, -120));

    expect(offers, [-20.0, -100.0]);
    // The first part is taken whole, the second one except for 70 pixels.
    expect(controller.offset, 70);
  });

  testWidgets('a list that moves by itself never moves the container', (
    tester,
  ) async {
    final controller = await pumpList(tester, 50);

    controller.jumpTo(1000);
    await tester.pump();
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
    await tester.pumpAndSettle();

    expect(controller.offset, 0);
    expect(offers, isEmpty);
  });

  testWidgets('a drag that moved the container does not fling the list', (
    tester,
  ) async {
    final controller = await pumpList(tester, 50);
    engaged = true;
    consume = (_, offset) => 0;

    await tester.flingFrom(const Offset(400, 500), const Offset(0, -200), 2000);
    await tester.pumpAndSettle();

    expect(offers, isNotEmpty);
    expect(controller.offset, 0);
  });
}
