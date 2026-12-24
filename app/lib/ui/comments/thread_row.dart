import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import 'thread_layout.dart';

/// One row of a comment thread: the guide lines of its ancestors on the left
/// and [child] indented behind them.
///
/// The gutter with the lines is tappable. A tap folds the comment whose line
/// is closest to the finger.
class ThreadRow extends StatelessWidget {
  const ThreadRow({
    super.key,
    required this.layout,
    required this.ancestors,
    required this.onTapGuide,
    required this.child,
    this.branchY,
    this.guideTop,
  });

  final ThreadLayout layout;

  /// The comments this row is nested under, outermost first. Its length is the
  /// row's depth.
  final List<CommentTreeNode> ancestors;

  final ValueChanged<CommentTreeNode> onTapGuide;
  final Widget child;

  /// Height at which the parent's guide branches into this row, or null for
  /// the middle of the row.
  final double? branchY;

  /// Height at which this row's own guide starts, or null when nothing is
  /// drawn below it.
  final double? guideTop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final depth = ancestors.length;
    final guides = layout.guidesFor(ancestors);
    final inset = layout.contentLeft(depth);
    final guideTop = this.guideTop;
    return CustomPaint(
      painter: _GuidePainter(
        lines: [
          for (var lane = 0; lane < guides.length; lane++)
            (
              x: layout.guideX(lane),
              color: ThreadLayout.guideColor(
                scheme,
                lane == guides.length - 1 ? depth - 1 : lane,
              ),
            ),
        ],
        branchY: branchY,
        branchEnd: inset,
        ownGuide: guideTop != null && layout.startsGuide(depth)
            ? (
                x: layout.guideX(depth),
                top: guideTop,
                color: ThreadLayout.guideColor(scheme, depth),
              )
            : null,
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Padding(
            padding: EdgeInsets.only(left: inset),
            child: child,
          ),
          if (guides.isNotEmpty)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: inset,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // Screen readers fold a comment from its own row.
                excludeFromSemantics: true,
                onTapUp: (details) => onTapGuide(
                  guides[layout.laneAt(
                    details.localPosition.dx,
                    guides.length,
                  )],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Paints the ancestor guides through the full height of a row, the curved
/// branch from the innermost one to the row's avatar, and the start of the
/// row's own guide.
class _GuidePainter extends CustomPainter {
  const _GuidePainter({
    required this.lines,
    required this.branchY,
    required this.branchEnd,
    required this.ownGuide,
  });

  final List<({double x, Color color})> lines;
  final double? branchY;
  final double branchEnd;
  final ({double x, double top, Color color})? ownGuide;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ThreadLayout.guideWidth;
    for (final line in lines) {
      canvas.drawLine(
        Offset(line.x, 0),
        Offset(line.x, size.height),
        paint..color = line.color,
      );
    }
    if (lines.isNotEmpty) {
      final x = lines.last.x;
      final y = branchY ?? size.height / 2;
      final radius = branchEnd - x;
      canvas.drawPath(
        Path()
          ..moveTo(x, y - radius)
          ..quadraticBezierTo(x, y, branchEnd, y),
        paint..color = lines.last.color,
      );
    }
    final own = ownGuide;
    if (own != null && own.top < size.height) {
      canvas.drawLine(
        Offset(own.x, own.top),
        Offset(own.x, size.height),
        paint..color = own.color,
      );
    }
  }

  @override
  bool shouldRepaint(_GuidePainter oldDelegate) =>
      !listEquals(oldDelegate.lines, lines) ||
      oldDelegate.branchY != branchY ||
      oldDelegate.branchEnd != branchEnd ||
      oldDelegate.ownGuide != ownGuide;
}
