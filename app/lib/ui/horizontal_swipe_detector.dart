import 'package:flutter/material.dart';

/// The direction a deliberate horizontal swipe must move in.
enum SwipeDirection { left, right }

/// Fires [onSwipe] for a deliberate horizontal swipe in [direction] while
/// leaving every other gesture to its child.
///
/// It listens to raw pointer events instead of joining the gesture arena, so
/// video seek bars, zoomable images and tap/double-tap detectors keep working.
/// Mostly vertical drags, pinches, and swipes that start inside
/// [ignoreBottomHeight] or [ignoreLeftEdge] are ignored.
class HorizontalSwipeDetector extends StatefulWidget {
  const HorizontalSwipeDetector({
    super.key,
    required this.child,
    required this.onSwipe,
    this.direction = SwipeDirection.left,
    this.enabled = true,
    this.ignoreBottomHeight = 0,
    this.ignoreLeftEdge = 0,
  });

  final Widget child;
  final VoidCallback onSwipe;
  final SwipeDirection direction;
  final bool enabled;

  /// Height at the bottom of this widget where pointers are not tracked. Used
  /// to keep video control/seek-bar drags from triggering a swipe.
  final double ignoreBottomHeight;

  /// Width at the left edge where pointers are not tracked. iOS uses this
  /// strip for its interactive back gesture.
  final double ignoreLeftEdge;

  @override
  State<HorizontalSwipeDetector> createState() =>
      _HorizontalSwipeDetectorState();
}

class _HorizontalSwipeDetectorState extends State<HorizontalSwipeDetector> {
  /// A deliberate horizontal drag. 56 dp is about 14% of a phone's width: a
  /// quick flick clears it, while an accidental diagonal pan usually does not.
  static const _minDistance = 56.0;
  static const _verticalBias = 1.3;

  int? _pointer;
  double _dx = 0;
  double _dy = 0;

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    // A second finger means a pinch/zoom; leave that gesture alone. Clearing
    // the tracked pointer also ensures the swipe never fires at its end.
    if (_pointer != null) {
      _pointer = null;
      return;
    }
    final position = event.localPosition;
    if (widget.ignoreLeftEdge > 0 && position.dx < widget.ignoreLeftEdge) {
      return;
    }
    final size = context.size;
    if (size != null &&
        widget.ignoreBottomHeight > 0 &&
        position.dy > size.height - widget.ignoreBottomHeight) {
      return;
    }
    _pointer = event.pointer;
    _dx = 0;
    _dy = 0;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _dx += event.delta.dx;
    _dy += event.delta.dy;
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (!widget.enabled) return;
    if (_dx.abs() < _minDistance) return;
    if (_dx.abs() < _dy.abs() * _verticalBias) return;
    final matches = switch (widget.direction) {
      SwipeDirection.left => _dx < 0,
      SwipeDirection.right => _dx > 0,
    };
    if (!matches) return;
    widget.onSwipe();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _pointer) _pointer = null;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: widget.child,
    );
  }
}
