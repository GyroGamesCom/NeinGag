import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'axis_drag.dart';
import 'interactive_pop_route.dart';
import 'viewer_motion.dart';

/// Makes a page closable by swiping it to the right from anywhere, not just
/// from the screen's edge.
///
/// Does nothing when the page is not on an [InteractivePopRoute] or cannot be
/// popped right now.
class SwipeBackArea extends StatefulWidget {
  const SwipeBackArea({super.key, this.canSwipe, required this.child});

  /// Lets the page keep horizontal drags for itself, e.g. to pan a picture.
  final ValueGetter<bool>? canSwipe;
  final Widget child;

  @override
  State<SwipeBackArea> createState() => _SwipeBackAreaState();
}

class _SwipeBackAreaState extends State<SwipeBackArea> {
  InteractivePopRoute<dynamic>? _route;
  bool _crossedThreshold = false;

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
    _crossedThreshold = false;
    _route?.startSlide(reduceMotion: ViewerMotion.reduceMotion(context));
  }

  void _update(Offset delta) {
    final route = _route;
    if (route == null) return;
    route.updateSlide(delta.dx / _width);
    if (!_crossedThreshold && _pastThreshold(route)) {
      _crossedThreshold = true;
      HapticFeedback.selectionClick();
    }
  }

  void _end(Velocity velocity) {
    final route = _route;
    if (route == null) return;
    final dx = velocity.pixelsPerSecond.dx;
    final commit =
        dx > ViewerMotion.flingVelocity ||
        (dx > -ViewerMotion.counterFlingVelocity && _pastThreshold(route));
    // The keyboard would otherwise outlive the page it belongs to.
    if (commit) FocusManager.instance.primaryFocus?.unfocus();
    route.endSlide(commit: commit, velocity: dx / _width);
  }

  bool _pastThreshold(InteractivePopRoute<dynamic> route) =>
      route.slideProgress > InteractivePopRoute.slideCommitFraction;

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
