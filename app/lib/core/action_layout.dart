import 'settings.dart';

/// Grid step (logical pixels) that dragged action buttons snap to.
const postActionSnapStep = 8.0;

/// Minimum free space kept between action buttons.
const postActionGap = 8.0;

/// Resolves desired horizontal positions into a non-overlapping row.
///
/// Buttons are ordered by their centres, packed with at least [postActionGap]
/// between them (or a smaller gap when the row is tight) and then pulled back
/// from the right edge as needed so the row fits inside [totalWidth].
Map<String, double> resolvePostActionLefts({
  required Map<String, double> widths,
  required Map<String, double> desiredLefts,
  required double totalWidth,
}) {
  if (widths.isEmpty) return const {};

  final centres = <String, double>{
    for (final id in widths.keys) id: (desiredLefts[id] ?? 0) + widths[id]! / 2,
  };
  final ordered = widths.keys.toList()
    ..sort((a, b) {
      final byCentre = centres[a]!.compareTo(centres[b]!);
      if (byCentre != 0) return byCentre;
      return _specIndex(a).compareTo(_specIndex(b));
    });

  final sumWidths = widths.values.fold(0.0, (sum, width) => sum + width);
  final spare = totalWidth - sumWidths;
  final gap = ordered.length <= 1
      ? 0.0
      : (spare / (ordered.length - 1)).clamp(0.0, postActionGap).toDouble();

  final lefts = <String, double>{};
  var cursor = 0.0;
  for (final id in ordered) {
    final width = widths[id]!;
    final travel = totalWidth - width;
    final maxLeft = travel < 0 ? 0.0 : travel;
    var left = (desiredLefts[id] ?? 0).clamp(0.0, maxLeft).toDouble();
    if (left < cursor) left = cursor;
    lefts[id] = left;
    cursor = left + width + gap;
  }

  // Pull buttons back from the right edge only as far as needed, keeping the
  // gaps, so a button at the far left that cannot move does not leave the
  // ones on the right hanging off the row.
  var bound = totalWidth;
  for (final id in ordered.reversed) {
    final width = widths[id]!;
    if (lefts[id]! + width > bound) lefts[id] = bound - width;
    bound = lefts[id]! - gap;
  }
  // If the buttons are wider than the row altogether, keep the first one on
  // screen and let the overflow fall off the right instead.
  final firstLeft = lefts[ordered.first]!;
  if (firstLeft < 0) {
    for (final id in ordered) {
      lefts[id] = lefts[id]! - firstLeft;
    }
  }
  return lefts;
}

int _specIndex(String id) {
  final index = postActionSpecs.indexWhere((spec) => spec.id == id);
  return index < 0 ? postActionSpecs.length : index;
}
