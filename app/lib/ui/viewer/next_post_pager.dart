import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'axis_drag.dart';
import 'viewer_motion.dart';

/// Slides the media to the next post with a swipe to the left.
///
/// The media follows the finger at first and moves on by itself after
/// [ViewerMotion.nextPostDistance].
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
    this.onEnd,
    this.haptics = false,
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

  /// Called after a swipe that found no next post.
  final VoidCallback? onEnd;

  /// Whether to give a tactile tick once the swipe has gone far enough.
  final bool haptics;
  final Widget child;

  @override
  State<NextPostPager> createState() => NextPostPagerState();
}

/// Lets a swipe that starts on [child] move [pager]'s media to the next post,
/// for what is shown next to the media and belongs to the same post.
class NextPostSwipeArea extends StatelessWidget {
  const NextPostSwipeArea({
    super.key,
    required this.pager,
    required this.enabled,
    required this.child,
  });

  final GlobalKey<NextPostPagerState> pager;

  /// Checked when a drag starts, on top of the pager's own
  /// [NextPostPager.enabled].
  final ValueGetter<bool> enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AxisDragDetector(
      axis: Axis.horizontal,
      canStart: (direction) =>
          enabled() && (pager.currentState?._canStart(direction) ?? false),
      onStart: (direction, position) =>
          pager.currentState?._start(direction, position),
      onUpdate: (delta) => pager.currentState?._update(delta),
      onEnd: (velocity) => pager.currentState?._end(velocity),
      onCancel: () => pager.currentState?._cancel(),
      child: child,
    );
  }
}

class NextPostPagerState extends State<NextPostPager>
    with SingleTickerProviderStateMixin {
  /// How fast the media sets off when it moves on by itself, in widths per
  /// second: about as fast as the finger was moving it.
  static const _leaveVelocity = 1.5;

  /// Keeps two pictures from looking like one while they move.
  static const _gap = 16.0;

  late final AnimationController _offset = AnimationController.unbounded(
    vsync: this,
  );
  double _width = 1;
  double _dragged = 0;

  /// How far the finger has gone since the swipe began.
  Offset _travelled = Offset.zero;

  /// Whether the media still follows the finger that is down.
  bool _held = false;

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
    _travelled = Offset.zero;
    _held = true;
  }

  void _update(Offset delta) {
    if (!_held) return;
    _travelled += delta;
    _dragged = math.min(0, _dragged + delta.dx);
    _offset.value = widget.next != null
        ? _dragged
        : -ViewerMotion.rubberBand(-_dragged, _width);
    if (widget.next != null &&
        -_travelled.dx >= ViewerMotion.nextPostDistance &&
        -_travelled.dx > _travelled.dy.abs()) {
      if (widget.haptics) HapticFeedback.selectionClick();
      _leave(-_leaveVelocity * _width);
    }
  }

  void _end(Velocity velocity) {
    if (!_held) return;
    final dx = velocity.pixelsPerSecond.dx;
    if (widget.next == null) {
      _return(0);
      widget.onEnd?.call();
    } else if (dx < -ViewerMotion.nextPostFlingVelocity &&
        -_travelled.dx >= ViewerMotion.nextPostFlingDistance) {
      _leave(dx);
    } else {
      _return(dx);
    }
  }

  void _cancel() {
    if (_held) _return(0);
  }

  void _leave(double velocity) {
    _held = false;
    _leaving = true;
    _settle(-_pageExtent, velocity).then((_) {
      if (mounted && _leaving) _arrive();
    });
  }

  void _return(double velocity) {
    _held = false;
    _settle(0, velocity);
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
      onCancel: _cancel,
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
