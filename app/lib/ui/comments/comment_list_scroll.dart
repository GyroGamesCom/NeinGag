import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:neingag/models/models.dart';

import 'comment_highlight.dart';

/// Identifies the list item that holds a whole top-level thread.
class CommentThreadKey extends GlobalObjectKey {
  const CommentThreadKey(Comment super.value);
}

/// The laid out row of [comment], or null when it is not built right now.
RenderBox? commentRowBox(Comment comment) => _boxOf(CommentRowKey(comment));

/// The laid out list item of the top-level [comment], or null when it is not
/// built right now.
RenderBox? commentThreadBox(Comment comment) =>
    _boxOf(CommentThreadKey(comment));

RenderBox? _boxOf(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  return box is RenderBox && box.attached && box.hasSize ? box : null;
}

/// The scroll offset at which [box] touches the top of the list.
///
/// It only depends on what is above [box], so it stays valid across a change
/// that happens at or below it.
double revealOffsetOf(RenderBox box) =>
    RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;

/// Keeps a resting list inside its extents when its content gets shorter.
///
/// Folding a long thread near the end of the list can leave less content than
/// the list was scrolled to. The platform physics then show the gap and glide
/// back; this corrects the position while the frame is still being laid out.
/// Everything else is left to the physics of the surrounding
/// [ScrollConfiguration].
class SettledScrollPhysics extends ScrollPhysics {
  const SettledScrollPhysics({super.parent});

  @override
  SettledScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      SettledScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final pixels = super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
    if (isScrolling) return pixels;
    return clampDouble(
      pixels,
      newPosition.minScrollExtent,
      newPosition.maxScrollExtent,
    );
  }
}

/// Lets the comment list hold one row still while rows above it change.
///
/// Newly loaded replies are sorted into the tree by the comment they answer,
/// which is often further up than the reader is. The shift is corrected during
/// layout, so the frame with the misplaced content is never painted.
class SliverScrollAnchor extends SingleChildRenderObjectWidget {
  const SliverScrollAnchor({super.key, required Widget sliver})
    : super(child: sliver);

  @override
  RenderSliverScrollAnchor createRenderObject(BuildContext context) =>
      RenderSliverScrollAnchor();
}

class RenderSliverScrollAnchor extends RenderProxySliver {
  RenderBox? _row;
  double _rowOffset = 0;

  /// Keeps [row] where it is on screen through the next layout.
  void hold(RenderBox row) {
    _row = row;
    _rowOffset = _offsetOf(row);
  }

  /// Distance from the start of this sliver to [row]. Independent of how far
  /// the list is scrolled.
  double _offsetOf(RenderBox row) =>
      MatrixUtils.transformPoint(row.getTransformTo(this), Offset.zero).dy +
      constraints.scrollOffset;

  @override
  void performLayout() {
    super.performLayout();
    final row = _row;
    if (row == null) return;
    final pending = geometry!.scrollOffsetCorrection;
    if (pending != null) {
      // The list moved its own origin and compensates for it by itself.
      _rowOffset += pending;
      return;
    }
    _row = null;
    if (!row.attached) return;
    final shift = math.max(
      _offsetOf(row) - _rowOffset,
      -constraints.scrollOffset,
    );
    if (!shift.isFinite || shift.abs() < 0.5) return;
    // The viewport applies the correction and lays the list out again before
    // anything is painted.
    geometry = SliverGeometry(scrollOffsetCorrection: shift);
  }
}
