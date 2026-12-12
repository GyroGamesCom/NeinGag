import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/action_layout.dart';

void main() {
  test('separates stacked buttons with the minimum gap', () {
    final lefts = resolvePostActionLefts(
      widths: {'up': 60, 'down': 60, 'comments': 60},
      desiredLefts: {'up': 0, 'down': 0, 'comments': 0},
      totalWidth: 300,
    );

    expect(lefts['up'], 0);
    expect(lefts['down'], 68);
    expect(lefts['comments'], 136);
  });

  test('pushed neighbours get the nearest free spot', () {
    final lefts = resolvePostActionLefts(
      widths: {'up': 60, 'down': 60},
      desiredLefts: {'up': 100, 'down': 100},
      totalWidth: 300,
    );

    expect(lefts['up'], 100);
    expect(lefts['down'], 168);
    expect(lefts['down']! - (lefts['up']! + 60), postActionGap);
  });

  test('a fully packed row stays inside its bounds', () {
    final lefts = resolvePostActionLefts(
      widths: {'up': 60, 'down': 60},
      desiredLefts: {'up': 500, 'down': 500},
      totalWidth: 300,
    );

    expect(lefts['up'], 172);
    expect(lefts['down'], 240);
    expect(lefts['down']! + 60, 300);
  });
}
