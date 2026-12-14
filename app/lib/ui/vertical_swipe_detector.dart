import 'package:flutter/material.dart';

/// Fires [onSwipeDown] for a deliberate downward swipe while leaving other
/// gestures to its child.
///
/// It listens to raw pointer events instead of joining the gesture arena, so
/// zoomable images and their pan gestures keep working while a downward swipe
/// at rest can dismiss the viewer.
class VerticalSwipeDetector extends StatefulWidget {
  const VerticalSwipeDetector({
    super.key,
    required this.child,
    required this.onSwipeDown,
    this.enabled = true,
    this.ignoreBottomHeight = 0,
  });

  final Widget child;
  final VoidCallback onSwipeDown;
  final bool enabled;

  /// Height at the bottom of this widget where pointers are not tracked. Used
  /// to keep video control/seek-bar drags from dismissing the viewer.
  final double ignoreBottomHeight;

  @override
  State<VerticalSwipeDetector> createState() => _VerticalSwipeDetectorState();
}

class _VerticalSwipeDetectorState extends State<VerticalSwipeDetector> {
  static const _minDistance = 56.0;
  static const _horizontalBias = 1.3;

  int? _pointer;
  double _dx = 0;
  double _dy = 0;

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    if (_pointer != null) {
      _pointer = null;
      return;
    }
    final size = context.size;
    if (size != null &&
        widget.ignoreBottomHeight > 0 &&
        event.localPosition.dy > size.height - widget.ignoreBottomHeight) {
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
    if (_dy < _minDistance) return;
    if (_dy < _dx.abs() * _horizontalBias) return;
    widget.onSwipeDown();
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
