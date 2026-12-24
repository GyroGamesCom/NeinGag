import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Recognizes a one-finger drag along [axis].
///
/// Flutter's own drag recognizers accept either direction and keep going when
/// more fingers land. The viewer needs a recognizer that
///
///  * asks [canStart] for the direction the finger actually took, and leaves
///    the gesture arena to others when that direction does nothing here,
///  * locks to one axis: a mostly vertical movement never becomes a horizontal
///    drag and the other way round,
///  * bails out as soon as a second finger lands, so a pinch never moves the
///    page.
///
/// Because it competes in the arena like any other recognizer, a widget deeper
/// in the tree (the video seek bar, a scrolling comment list) naturally wins
/// the drags that start on it.
class AxisDragGestureRecognizer extends OneSequenceGestureRecognizer {
  AxisDragGestureRecognizer({required this.axis, super.debugOwner})
    : super(allowedButtonsFilter: _onlyPrimaryButton);

  Axis axis;

  /// Whether a drag that starts out in this direction has anything to do.
  bool Function(AxisDirection direction)? canStart;

  /// Called with the direction and the global position the drag was accepted
  /// at. Updates are measured from there, so nothing jumps by the touch slop.
  void Function(AxisDirection direction, Offset position)? onStart;

  /// The finger's movement in both axes. Only the start is locked to [axis];
  /// a picture being thrown away follows the finger freely.
  ValueChanged<Offset>? onUpdate;
  ValueChanged<Velocity>? onEnd;
  VoidCallback? onCancel;

  static bool _onlyPrimaryButton(int buttons) => buttons == kPrimaryButton;

  _DragPhase _phase = _DragPhase.idle;
  int? _pointer;
  Offset _origin = Offset.zero;
  Offset _last = Offset.zero;
  bool _wonArena = false;
  AxisDirection? _direction;
  VelocityTracker? _velocity;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (_phase != _DragPhase.idle) {
      // A second finger: this is a pinch now. Every finger stays tracked until
      // it lifts, so what is left of the pinch cannot start a new drag either.
      _giveUp();
      return;
    }
    _phase = _DragPhase.possible;
    _pointer = event.pointer;
    _origin = _last = event.position;
    _wonArena = false;
    _direction = null;
    _velocity = VelocityTracker.withKind(event.kind);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer == _pointer) {
      if (event is PointerMoveEvent) {
        _move(event);
      } else if (event is PointerUpEvent) {
        _finish();
      } else if (event is PointerCancelEvent) {
        _giveUp();
      }
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  void _move(PointerMoveEvent event) {
    if (!event.synthesized) {
      _velocity?.addPosition(event.timeStamp, event.position);
    }
    switch (_phase) {
      case _DragPhase.idle:
      case _DragPhase.done:
        return;
      case _DragPhase.dragging:
        final delta = event.position - _last;
        _last = event.position;
        final update = onUpdate;
        if (update != null) {
          invokeCallback<void>('onUpdate', () => update(delta));
        }
      case _DragPhase.possible:
        final moved = event.position - _origin;
        final (main, cross) = switch (axis) {
          Axis.horizontal => (moved.dx, moved.dy),
          Axis.vertical => (moved.dy, moved.dx),
        };
        final slop = computeHitSlop(event.kind, gestureSettings);
        if (cross.abs() > slop && cross.abs() >= main.abs()) {
          _giveUp();
          return;
        }
        if (main.abs() <= slop) return;
        final direction = switch (axis) {
          Axis.horizontal =>
            main > 0 ? AxisDirection.right : AxisDirection.left,
          Axis.vertical => main > 0 ? AxisDirection.down : AxisDirection.up,
        };
        if (!(canStart?.call(direction) ?? true)) {
          _giveUp();
          return;
        }
        _last = event.position;
        _direction = direction;
        if (_wonArena) {
          _begin();
        } else {
          resolve(GestureDisposition.accepted);
        }
    }
  }

  void _begin() {
    final direction = _direction;
    if (_phase != _DragPhase.possible || direction == null) return;
    _phase = _DragPhase.dragging;
    final start = onStart;
    if (start != null) {
      invokeCallback<void>('onStart', () => start(direction, _last));
    }
  }

  void _finish() {
    if (_phase != _DragPhase.dragging) {
      _giveUp();
      return;
    }
    _phase = _DragPhase.done;
    final velocity = (_velocity?.getVelocity() ?? Velocity.zero).clampMagnitude(
      0,
      kMaxFlingVelocity,
    );
    final end = onEnd;
    if (end != null) invokeCallback<void>('onEnd', () => end(velocity));
  }

  void _giveUp() {
    final wasDragging = _phase == _DragPhase.dragging;
    _phase = _DragPhase.done;
    resolve(GestureDisposition.rejected);
    final cancel = onCancel;
    if (wasDragging && cancel != null) {
      invokeCallback<void>('onCancel', cancel);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _pointer) return;
    // Being the last recognizer left also wins the arena, possibly before the
    // finger moved at all. The drag itself still waits for a direction.
    _wonArena = true;
    _begin();
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _pointer && _phase == _DragPhase.possible) {
      _phase = _DragPhase.done;
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _phase = _DragPhase.idle;
    _pointer = null;
    _velocity = null;
  }

  @override
  String get debugDescription => '${axis.name} viewer drag';
}

enum _DragPhase { idle, possible, dragging, done }

/// Reports one-finger drags along [axis] that start on [child]. See
/// [AxisDragGestureRecognizer] for how it shares the screen with others.
class AxisDragDetector extends StatelessWidget {
  const AxisDragDetector({
    super.key,
    required this.axis,
    required this.canStart,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.onCancel,
    required this.child,
  });

  final Axis axis;
  final bool Function(AxisDirection direction) canStart;
  final void Function(AxisDirection direction, Offset position) onStart;
  final ValueChanged<Offset> onUpdate;
  final ValueChanged<Velocity> onEnd;

  /// Called instead of [onEnd] when a second finger or the system takes the
  /// drag away.
  final VoidCallback onCancel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        AxisDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<AxisDragGestureRecognizer>(
              () => AxisDragGestureRecognizer(axis: axis, debugOwner: this),
              (recognizer) => recognizer
                ..axis = axis
                ..gestureSettings = settings
                ..canStart = canStart
                ..onStart = onStart
                ..onUpdate = onUpdate
                ..onEnd = onEnd
                ..onCancel = onCancel,
            ),
      },
      child: child,
    );
  }
}
