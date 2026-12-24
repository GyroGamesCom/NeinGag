import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'interactive_pop_route.dart';
import 'viewer_motion.dart';

/// Tracks a picture or video that is being thrown away with a vertical drag.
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

  /// Fraction of the page height at which the backdrop is fully gone.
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
  double _height = 1;
  bool _crossedThreshold = false;
  bool _reduceMotion = false;
  bool _dismissed = false;

  /// Whether the media is away from its place, held or still settling.
  bool get isActive => _offset != Offset.zero;

  double get _distance => allowUpward ? _offset.dy.abs() : _offset.dy;

  /// 0 while the media is in place, 1 once the backdrop is gone.
  double get progress =>
      (_distance / (_height * _fadeFraction)).clamp(0.0, 1.0);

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

  void start(BuildContext context, Offset position) {
    final route = InteractivePopRoute.maybeOf(context);
    if (route == null) return;
    _settle.stop();
    _route = route..startDrop();
    _height = math.max(1, MediaQuery.sizeOf(context).height);
    _reduceMotion = ViewerMotion.reduceMotion(context);
    // Media caught while springing back keeps its grip point; moving it would
    // shift the picture.
    if (!isActive) _pivot = position;
    _crossedThreshold = false;
  }

  void update(Offset delta) {
    if (_route == null || _dismissed) return;
    _offset += delta;
    if (!_crossedThreshold && _pastThreshold) {
      _crossedThreshold = true;
      HapticFeedback.selectionClick();
    }
    notifyListeners();
  }

  bool get _pastThreshold => _distance > _height * commitFraction;

  /// Lets go of the media. It either dismisses the page or springs back.
  ///
  /// With [heroTakesOver] a shared-element flight carries the picture back to
  /// where it was opened from, starting at its current position. Otherwise it
  /// keeps flying the way it was thrown while the page fades out.
  void end(Velocity velocity, {bool heroTakesOver = false}) {
    final route = _route;
    if (route == null || _dismissed) return;
    final speed = velocity.pixelsPerSecond;
    // Positive means away from the resting place.
    final outward = allowUpward && _offset.dy < 0 ? -speed.dy : speed.dy;
    final commit =
        route.isCurrent &&
        _distance > 0 &&
        (outward > ViewerMotion.flingVelocity ||
            (outward > -ViewerMotion.counterFlingVelocity && _pastThreshold));
    if (!commit) {
      _springBack(speed);
      return;
    }
    _dismissed = true;
    route.commitDrop();
    if (heroTakesOver || _reduceMotion) return;
    final direction = _offset.dy < 0 ? -1.0 : 1.0;
    _settleFrom = _offset;
    _settleTo = _offset + Offset(speed.dx * 0.1, direction * _height * 0.45);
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
