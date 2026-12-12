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

  test('wide buttons on the right squeeze in next to a pinned left one', () {
    // Bookmark at the far left, the rest asked for the far right but are
    // wider than in the settings preview.
    final lefts = resolvePostActionLefts(
      widths: {'save': 40, 'up': 80, 'down': 70, 'comments': 70},
      desiredLefts: {'save': 0, 'up': 150, 'down': 230, 'comments': 260},
      totalWidth: 300,
    );

    expect(lefts['save'], 0);
    expect(lefts['comments']! + 70, lessThanOrEqualTo(300));
    expect(lefts['down']! + 70, lessThanOrEqualTo(lefts['comments']!));
    expect(lefts['up']! + 80, lessThanOrEqualTo(lefts['down']!));
    expect(lefts['save']! + 40, lessThanOrEqualTo(lefts['up']!));
  });
}
