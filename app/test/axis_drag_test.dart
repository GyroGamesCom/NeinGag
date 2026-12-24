import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/viewer/axis_drag.dart';

void main() {
  late List<String> events;

  setUp(() => events = []);

  AxisDragDetector detector({
    String name = '',
    Axis axis = Axis.vertical,
    bool Function(AxisDirection direction)? canStart,
    Widget child = const SizedBox.expand(),
  }) {
    return AxisDragDetector(
      axis: axis,
      canStart: canStart ?? (_) => true,
      onStart: (direction, _) => events.add('${name}start ${direction.name}'),
      onUpdate: (delta) => events.add('${name}move ${delta.dx},${delta.dy}'),
      onEnd: (_) => events.add('${name}end'),
      onCancel: () => events.add('${name}cancel'),
      child: child,
    );
  }

  testWidgets('follows the finger once it left the touch slop', (tester) async {
    await tester.pumpWidget(detector());

    final finger = await tester.startGesture(const Offset(200, 200));
    await finger.moveBy(const Offset(0, 10));
    expect(events, isEmpty);
    await finger.moveBy(const Offset(0, 12));
    await finger.moveBy(const Offset(5, 30));
    await finger.up();

    // The slop itself is not part of the movement, so nothing jumps.
    expect(events, ['start down', 'move 5.0,30.0', 'end']);
  });

  testWidgets('leaves movements along the other axis alone', (tester) async {
    await tester.pumpWidget(detector());

    final finger = await tester.startGesture(const Offset(200, 200));
    await finger.moveBy(const Offset(30, 10));
    await finger.moveBy(const Offset(0, 100));
    await finger.up();

    expect(events, isEmpty);
  });

  testWidgets('gives up a direction that has nothing to do', (tester) async {
    await tester.pumpWidget(
      detector(
        name: 'outer ',
        child: detector(
          name: 'inner ',
          canStart: (direction) => direction == AxisDirection.up,
        ),
      ),
    );

    await tester.dragFrom(const Offset(200, 200), const Offset(0, 60));
    expect(events, ['outer start down', 'outer move 0.0,40.0', 'outer end']);

    events.clear();
    await tester.dragFrom(const Offset(200, 200), const Offset(0, -60));
    expect(events, ['inner start up', 'inner move 0.0,-40.0', 'inner end']);
  });

  testWidgets('a second finger ends the drag', (tester) async {
    await tester.pumpWidget(detector());

    final first = await tester.startGesture(const Offset(200, 200));
    await first.moveBy(const Offset(0, 30));
    final second = await tester.startGesture(const Offset(300, 200));
    await first.moveBy(const Offset(0, 30));
    await second.up();
    await first.moveBy(const Offset(0, 30));
    await first.up();

    expect(events, ['start down', 'cancel']);
  });
}
