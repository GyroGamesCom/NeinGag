import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'axis_drag.dart';
import 'viewer_motion.dart';

/// Slides the media to the next post with a left drag.
///
/// Only forward: dragging right belongs to the page's swipe back. Where there
/// is no next post the media gives a little and springs back, so the swipe is
/// answered instead of ignored.
class NextPostPager extends StatefulWidget {
  const NextPostPager({
    super.key,
    required this.enabled,
    required this.next,
    required this.onNext,
    required this.child,
  });

  /// Checked when a drag starts, so it may depend on state that does not
  /// rebuild this widget.
  final ValueGetter<bool> enabled;

  /// A preview of the next post, or null at the end of the list.
  final Widget? next;

  /// Called once the preview is fully in place. The parent then swaps [child]
  /// for the real next post.
  final VoidCallback onNext;
  final Widget child;

  @override
  State<NextPostPager> createState() => _NextPostPagerState();
}

class _NextPostPagerState extends State<NextPostPager>
    with SingleTickerProviderStateMixin {
  static const _commitFraction = 0.35;

  /// Keeps two pictures from looking like one while they move.
  static const _gap = 16.0;

  late final AnimationController _offset = AnimationController.unbounded(
    vsync: this,
  );
  double _width = 1;
  double _dragged = 0;

  /// Set while a released page is on its way out.
  bool _leaving = false;

  double get _pageExtent => _width + _gap;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _canStart(AxisDirection direction) =>
      direction == AxisDirection.left && widget.enabled();

  void _start(AxisDirection direction, Offset position) {
    // Swiping again before the last page has settled finishes it right away, so
    // quick swipes through several posts are never dropped.
    if (_leaving) _arrive();
    _offset.stop();
    _dragged = _offset.value;
  }

  void _update(Offset delta) {
    _dragged = math.min(0, _dragged + delta.dx);
    _offset.value = widget.next != null
        ? _dragged
        : -ViewerMotion.rubberBand(-_dragged, _width);
  }

  void _end(Velocity velocity) {
    final dx = velocity.pixelsPerSecond.dx;
    final commit =
        widget.next != null &&
        (dx < -ViewerMotion.flingVelocity ||
            (dx < ViewerMotion.counterFlingVelocity &&
                -_dragged > _width * _commitFraction));
    if (commit) {
      _leaving = true;
      _settle(-_pageExtent, dx).then((_) {
        if (mounted && _leaving) _arrive();
      });
    } else {
      _settle(0, widget.next == null ? 0 : dx);
    }
  }

  TickerFuture _settle(double to, double velocity) => _offset.animateWith(
    ViewerMotion.settle(
      from: _offset.value,
      to: to,
      velocity: velocity,
      unitsPerPixel: 1,
      reduceMotion: ViewerMotion.reduceMotion(context),
    ),
  );

  void _arrive() {
    _leaving = false;
    _offset.value = 0;
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    return AxisDragDetector(
      axis: Axis.horizontal,
      canStart: _canStart,
      onStart: _start,
      onUpdate: _update,
      onEnd: _end,
      onCancel: () => _settle(0, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = math.max(1, constraints.maxWidth);
          return AnimatedBuilder(
            animation: _offset,
            child: widget.child,
            builder: (context, child) {
              final next = widget.next;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Transform.translate(
                    offset: Offset(_offset.value, 0),
                    child: child,
                  ),
                  if (next != null && _offset.value < 0)
                    Transform.translate(
                      offset: Offset(_offset.value + _pageExtent, 0),
                      child: next,
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
