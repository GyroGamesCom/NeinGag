import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'axis_drag.dart';
import 'interactive_pop_route.dart';
import 'viewer_motion.dart';

/// Tracks a picture or video that is being thrown away, either with a vertical
/// drag or with a short swipe to the right.
///
/// The media follows the finger in both axes and shrinks a little while the
/// black behind it fades, so the page it was opened from shows through before
/// the finger decides. [MediaDismissTransform] moves the media; the page reads
/// [backdropOpacity] and [chromeOpacity] for everything around it.
class MediaDismissController extends ChangeNotifier {
  MediaDismissController({
    required TickerProvider vsync,
    this.allowUpward = false,
  }) {
    _settle = AnimationController.unbounded(vsync: vsync)
      ..addListener(_onSettleTick);
  }

  /// Fraction of the page height that dismisses when the finger lets go.
  static const commitFraction = 0.2;

  /// Fraction of the page at which the backdrop is fully gone.
  static const _fadeFraction = 0.4;
  static const _flyOutDuration = Duration(milliseconds: 260);

  /// Whether throwing the media upwards dismisses it as well.
  final bool allowUpward;

  late final AnimationController _settle;
  InteractivePopRoute<dynamic>? _route;
  Offset _offset = Offset.zero;
  Offset _pivot = Offset.zero;
  Offset _settleFrom = Offset.zero;
  Offset _settleTo = Offset.zero;
  Size _page = const Size(1, 1);
  Axis _axis = Axis.vertical;
  bool _heroTakesOver = false;
  bool _crossedThreshold = false;
  bool _haptics = false;
  bool _reduceMotion = false;
  bool _dismissed = false;

  /// Whether the media is away from its place, held or still settling.
  bool get isActive => _offset != Offset.zero;

  double get _verticalDistance => allowUpward ? _offset.dy.abs() : _offset.dy;

  /// 0 while the media is in place, 1 once the backdrop is gone. Both axes
  /// count, so media caught mid-air by a drag along the other one never jumps.
  double get progress => math
      .max(
        _verticalDistance / (_page.height * _fadeFraction),
        _offset.dx / (_page.width * _fadeFraction),
      )
      .clamp(0.0, 1.0);

  double get backdropOpacity => 1 - progress;

  /// Titles and buttons get out of the way right at the start of the drag.
  double get chromeOpacity => (1 - progress * 4).clamp(0.0, 1.0);

  /// Moves the media with the finger and shrinks it around the point where the
  /// finger took hold, so that point stays under the finger.
  Matrix4 get transform {
    final scale = 1 - 0.2 * progress;
    return Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, _offset.dx + _pivot.dx * (1 - scale))
      ..setEntry(1, 3, _offset.dy + _pivot.dy * (1 - scale));
  }

  bool canStart(InteractivePopRoute<dynamic>? route) =>
      !_dismissed && route != null && route.canStartPop(InteractivePop.drop);

  /// Takes hold of the media at [position] for a drag along [axis].
  ///
  /// With [heroTakesOver] a shared-element flight carries dismissed media back
  /// to where it was opened from, starting at its current position. Otherwise it
  /// keeps going the way it was thrown while the page fades out. With [haptics]
  /// there is a tactile tick once it has gone far enough to be dismissed.
  void start(
    BuildContext context,
    Offset position, {
    Axis axis = Axis.vertical,
    bool heroTakesOver = false,
    bool haptics = false,
  }) {
    final route = InteractivePopRoute.maybeOf(context);
    if (route == null) return;
    _settle.stop();
    _route = route..startDrop();
    final size = MediaQuery.sizeOf(context);
    _page = Size(math.max(1, size.width), math.max(1, size.height));
    _axis = axis;
    _heroTakesOver = heroTakesOver;
    _reduceMotion = ViewerMotion.reduceMotion(context);
    // Media caught while springing back keeps its grip point; moving it would
    // shift the picture.
    if (!isActive) _pivot = position;
    _crossedThreshold = false;
    _haptics = haptics;
  }

  void update(Offset delta) {
    if (_route == null || _dismissed) return;
    _offset += delta;
    if (!_crossedThreshold && _pastThreshold) {
      _crossedThreshold = true;
      if (_haptics) HapticFeedback.selectionClick();
      if (_axis == Axis.horizontal) _dismiss(Offset.zero);
    }
    notifyListeners();
  }

  bool get _pastThreshold => switch (_axis) {
    Axis.horizontal => _offset.dx >= ViewerMotion.swipeDistance,
    Axis.vertical => _verticalDistance > _page.height * commitFraction,
  };

  /// Lets go of the media. It either dismisses the page or springs back.
  void end(Velocity velocity) {
    final route = _route;
    if (route == null || _dismissed) return;
    final speed = velocity.pixelsPerSecond;
    // Positive means away from the resting place.
    final (distance, outward, fling) = switch (_axis) {
      Axis.horizontal => (
        _offset.dx,
        speed.dx,
        ViewerMotion.swipeFlingVelocity,
      ),
      Axis.vertical => (
        _verticalDistance,
        allowUpward && _offset.dy < 0 ? -speed.dy : speed.dy,
        ViewerMotion.flingVelocity,
      ),
    };
    final commit =
        distance > 0 &&
        (outward > fling ||
            (outward > -ViewerMotion.counterFlingVelocity && _pastThreshold));
    if (commit && route.isCurrent) {
      _dismiss(speed);
    } else {
      _springBack(speed);
    }
  }

  void _dismiss(Offset speed) {
    final route = _route;
    if (route == null || !route.isCurrent) return;
    _dismissed = true;
    route.commitDrop();
    if (_heroTakesOver || _reduceMotion) return;
    _settleFrom = _offset;
    _settleTo =
        _offset +
        switch (_axis) {
          Axis.horizontal => Offset(_page.width * 0.4, speed.dy * 0.05),
          Axis.vertical => Offset(
            speed.dx * 0.1,
            (_offset.dy < 0 ? -1 : 1) * _page.height * 0.45,
          ),
        };
    _settle
      ..value = 0
      ..animateTo(1, duration: _flyOutDuration, curve: Curves.easeOut);
  }

  void cancel() {
    if (_route != null && !_dismissed) _springBack(Offset.zero);
  }

  void _springBack(Offset velocity) {
    final distance = _offset.distance;
    if (distance == 0) {
      _comeToRest();
      return;
    }
    _settleFrom = _offset;
    _settleTo = Offset.zero;
    // The part of the finger's speed that already points home, measured in
    // whole trips per second because the spring runs from 0 to 1.
    final homeward =
        -(velocity.dx * _offset.dx + velocity.dy * _offset.dy) /
        (distance * distance);
    _settle
        .animateWith(
          ViewerMotion.settle(
            from: 0,
            to: 1,
            velocity: homeward,
            unitsPerPixel: 1 / distance,
            reduceMotion: _reduceMotion,
          ),
        )
        .then((_) => _comeToRest());
  }

  void _comeToRest() {
    _offset = Offset.zero;
    _route?.cancelDrop();
    _route = null;
    notifyListeners();
  }

  void _onSettleTick() {
    _offset = Offset.lerp(_settleFrom, _settleTo, _settle.value)!;
    notifyListeners();
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }
}

/// Applies a [MediaDismissController]'s movement to the media.
class MediaDismissTransform extends StatelessWidget {
  const MediaDismissTransform({
    super.key,
    required this.controller,
    required this.child,
  });

  final MediaDismissController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) =>
          Transform(transform: controller.transform, child: child),
    );
  }
}

/// Dismisses full-screen media with a short swipe to the right.
///
/// The media gives way to the finger at once and leaves on its own after
/// [ViewerMotion.swipeDistance], so going back never takes a long
/// swipe.
class MediaSwipeBackDetector extends StatelessWidget {
  const MediaSwipeBackDetector({
    super.key,
    required this.controller,
    required this.canSwipe,
    this.heroTakesOver = false,
    this.haptics = false,
    required this.child,
  });

  final MediaDismissController controller;

  /// Checked when a swipe starts, so it may depend on state that does not
  /// rebuild this widget.
  final ValueGetter<bool> canSwipe;

  /// See [MediaDismissController.start].
  final bool heroTakesOver;
  final bool haptics;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AxisDragDetector(
      axis: Axis.horizontal,
      canStart: (direction) =>
          direction == AxisDirection.right &&
          canSwipe() &&
          controller.canStart(InteractivePopRoute.maybeOf(context)),
      onStart: (_, position) => controller.start(
        context,
        position,
        axis: Axis.horizontal,
        heroTakesOver: heroTakesOver,
        haptics: haptics,
      ),
      onUpdate: controller.update,
      onEnd: controller.end,
      onCancel: controller.cancel,
      child: child,
    );
  }
}
