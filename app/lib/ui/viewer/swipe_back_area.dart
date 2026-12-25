import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'axis_drag.dart';
import 'interactive_pop_route.dart';
import 'viewer_motion.dart';

/// Makes a page closable by swiping it to the right from anywhere, not just
/// from the screen's edge.
///
/// The page follows the finger at first and slides off on its own after
/// [ViewerMotion.swipeDistance], so going back never takes a long swipe.
///
/// Does nothing when the page is not on an [InteractivePopRoute] or cannot be
/// popped right now.
class SwipeBackArea extends StatefulWidget {
  const SwipeBackArea({
    super.key,
    this.canSwipe,
    this.haptics = false,
    required this.child,
  });

  /// Lets the page keep horizontal drags for itself, e.g. to pan a picture.
  final ValueGetter<bool>? canSwipe;

  /// Whether to give a tactile tick once the swipe has gone far enough.
  final bool haptics;
  final Widget child;

  @override
  State<SwipeBackArea> createState() => _SwipeBackAreaState();
}

class _SwipeBackAreaState extends State<SwipeBackArea> {
  InteractivePopRoute<dynamic>? _route;

  /// How far the finger has gone since the swipe began.
  Offset _travelled = Offset.zero;

  /// How fast a page that leaves on its own sets off, in page widths per
  /// second: about as fast as the finger was moving it.
  static const _leaveVelocity = 1.5;

  double get _width => context.size?.width ?? 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = InteractivePopRoute.maybeOf(context);
  }

  bool _canStart(AxisDirection direction) =>
      direction == AxisDirection.right &&
      (widget.canSwipe?.call() ?? true) &&
      (_route?.canStartPop(InteractivePop.slide) ?? false);

  void _start(AxisDirection direction, Offset position) {
    _travelled = Offset.zero;
    _route?.startSlide(reduceMotion: ViewerMotion.reduceMotion(context));
  }

  void _update(Offset delta) {
    final route = _route;
    if (route == null) return;
    route.updateSlide(delta.dx / _width);
    _travelled += delta;
    // A scroll that merely began sideways is not a swipe back.
    if (_travelled.dx < ViewerMotion.swipeDistance ||
        _travelled.dx <= _travelled.dy.abs() ||
        !route.isCurrent) {
      return;
    }
    if (widget.haptics) HapticFeedback.selectionClick();
    _close(route, _leaveVelocity);
  }

  void _close(InteractivePopRoute<dynamic> route, double velocity) {
    // The keyboard would otherwise outlive the page it belongs to.
    FocusManager.instance.primaryFocus?.unfocus();
    route.endSlide(commit: true, velocity: velocity);
  }

  void _end(Velocity velocity) {
    final route = _route;
    if (route == null) return;
    final dx = velocity.pixelsPerSecond.dx;
    if (dx > ViewerMotion.swipeFlingVelocity && _travelled.dx > 0) {
      _close(route, dx / _width);
    } else {
      route.endSlide(commit: false, velocity: dx / _width);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AxisDragDetector(
      axis: Axis.horizontal,
      canStart: _canStart,
      onStart: _start,
      onUpdate: _update,
      onEnd: _end,
      onCancel: () => _route?.endSlide(commit: false),
      child: widget.child,
    );
  }
}
