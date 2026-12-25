import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'viewer_motion.dart';

/// The gesture a route is following (or settling from) right now.
enum InteractivePop {
  /// None: the route runs its own enter and exit transitions.
  none,

  /// A swipe back. The page slides horizontally with the finger.
  slide,

  /// The picture is being thrown away. The page moves its content itself; the
  /// route only has to let the previous page show through.
  drop,
}

/// Lets a page be dragged off the screen while the previous page is already
/// visible underneath it.
///
/// The gestures drive the route's own animation controller, the way
/// Cupertino's back swipe does, so the navigator keeps painting the previous
/// page for exactly as long as it can be seen. A pop that does not come from a
/// gesture keeps the route's regular reverse transition.
mixin InteractivePopRoute<T> on PageRoute<T> {
  /// Keeps the route a hair away from "completed" while a picture is dragged.
  /// Only an unfinished transition makes the navigator paint what is below,
  /// and the difference is far too small to be seen.
  static const _seeThrough = 0.999;

  final ValueNotifier<InteractivePop> _gesture = ValueNotifier(
    InteractivePop.none,
  );
  NavigatorState? _slidingNavigator;
  double _releaseVelocity = 0;
  bool _reduceMotion = false;

  ValueListenable<InteractivePop> get interactivePop => _gesture;

  static InteractivePopRoute<dynamic>? maybeOf(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is InteractivePopRoute<dynamic> ? route : null;
  }

  /// Whether [gesture] may take hold of the page now. A page still settling
  /// back from the same gesture can be caught again mid-air.
  bool canStartPop(InteractivePop gesture) =>
      isCurrent && (_gesture.value == gesture || popGestureEnabled);

  void startSlide({bool reduceMotion = false}) {
    assert(canStartPop(InteractivePop.slide));
    _reduceMotion = reduceMotion;
    _releaseVelocity = 0;
    _gesture.value = InteractivePop.slide;
    controller!.stop();
    // Tells the navigator (and its heroes) that a finger is in charge.
    _slidingNavigator = navigator!..didStartUserGesture();
  }

  /// Moves the page by [delta], as a fraction of its width.
  void updateSlide(double delta) {
    // Something else may have popped or covered the page in the meantime.
    if (_slidingNavigator == null || !isCurrent) return;
    controller!.value -= delta;
  }

  /// Lets go of the page with a horizontal [velocity] in page widths per
  /// second. Closes the page when [commit] is true and springs back otherwise.
  void endSlide({required bool commit, double velocity = 0}) {
    final navigator = _slidingNavigator;
    if (navigator == null) return;
    _releaseVelocity = velocity;
    if (commit && isCurrent) {
      // Popping while the gesture is still registered keeps heroes grounded;
      // [createSimulation] then carries the page the rest of the way.
      navigator.pop();
    } else if (isActive) {
      _settle(to: 1, velocity: -velocity);
    }
    // The settling page must not swallow touches: the previous page is usable
    // as soon as the finger lifts, and a cancelled swipe can be repeated.
    _stopSliding();
  }

  void _stopSliding() {
    final navigator = _slidingNavigator;
    _slidingNavigator = null;
    if (navigator != null && navigator.mounted) navigator.didStopUserGesture();
  }

  void _settle({required double to, required double velocity}) {
    controller!
        .animateWith(_spring(to: to, velocity: velocity))
        // Only a spring that came to rest gets here, not one that was caught.
        .then((_) => _gesture.value = InteractivePop.none);
  }

  Simulation _spring({required double to, required double velocity}) {
    final width = navigator?.context.size?.width ?? 0;
    return ViewerMotion.settle(
      from: controller!.value,
      to: to,
      velocity: velocity,
      unitsPerPixel: 1 / (width > 0 ? width : 400),
      reduceMotion: _reduceMotion,
    );
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    if (forward || _gesture.value != InteractivePop.slide) {
      return super.createSimulation(forward: forward);
    }
    return _spring(to: 0, velocity: -_releaseVelocity);
  }

  /// Shows the previous page behind a picture that is about to be dragged.
  void startDrop() {
    assert(canStartPop(InteractivePop.drop));
    _gesture.value = InteractivePop.drop;
    controller!.value = _seeThrough;
  }

  /// The picture is back in its place; the page covers everything again.
  void cancelDrop() {
    if (_gesture.value != InteractivePop.drop || !isActive) return;
    controller!.value = 1;
    _gesture.value = InteractivePop.none;
  }

  /// Closes the page with the picture where the finger left it. This is an
  /// ordinary pop, so a hero starts its flight from the dragged position.
  void commitDrop() {
    if (_gesture.value == InteractivePop.drop && isCurrent) navigator!.pop();
  }

  @override
  void dispose() {
    final navigator = _slidingNavigator;
    _slidingNavigator = null;
    if (navigator != null) {
      // The page went away under the finger. Observers must not be notified
      // while the navigator is still updating its history.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) navigator.didStopUserGesture();
      });
    }
    _gesture.dispose();
    super.dispose();
  }
}

/// Builds the route's own transition; [gesture] says whether the page is being
/// thrown away, in which case it should only fade.
typedef InteractivePopTransitionBuilder = Widget Function(
  BuildContext context,
  Animation<double> animation,
  InteractivePop gesture,
  Widget child,
);

/// Combines an [InteractivePopRoute]'s own transition with the swipe back.
///
/// While the page is swiped its regular transition is parked at the end, where
/// every transition looks the same, and the page slides linearly instead. The
/// switch only ever happens with the page fully in place, so it cannot jump.
class InteractivePopTransition extends StatelessWidget {
  const InteractivePopTransition({
    super.key,
    required this.route,
    required this.animation,
    required this.builder,
    required this.child,
  });

  final InteractivePopRoute<dynamic> route;
  final Animation<double> animation;
  final InteractivePopTransitionBuilder builder;
  final Widget child;

  static final _slide = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  );

  /// Rounds the left corners like the screen's own as soon as the page leaves
  /// its place.
  static double _cornerRadius(double value) =>
      32 * ((1 - value) * 10).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<InteractivePop>(
      valueListenable: route.interactivePop,
      child: child,
      builder: (context, gesture, child) {
        final sliding = gesture == InteractivePop.slide;
        return CustomPaint(
          painter: _SlideBackdropPainter(animation, active: sliding),
          child: SlideTransition(
            position: sliding
                ? animation.drive(_slide)
                : const AlwaysStoppedAnimation(Offset.zero),
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, page) {
                final radius = sliding ? _cornerRadius(animation.value) : 0.0;
                return ClipRRect(
                  clipBehavior: radius > 0 ? Clip.antiAlias : Clip.none,
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(radius),
                  ),
                  child: page,
                );
              },
              child: builder(
                context,
                sliding ? kAlwaysCompleteAnimation : animation,
                gesture,
                child!,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Dims the previous page and drops a soft shadow from the page's left edge,
/// so the two read as separate sheets while one slides over the other.
class _SlideBackdropPainter extends CustomPainter {
  _SlideBackdropPainter(this.animation, {required this.active})
    : super(repaint: animation);

  static final _shadow = Paint()
    ..color = const Color(0x59000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);

  final Animation<double> animation;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final value = animation.value;
    if (!active || value >= 1 || value <= 0) return;
    final edge = size.width * (1 - value);
    final radius = InteractivePopTransition._cornerRadius(value);
    canvas.drawRect(
      // The previous page also shows through the corners cut off the page.
      Rect.fromLTWH(0, 0, edge + radius, size.height),
      Paint()..color = Color.fromRGBO(0, 0, 0, 0.32 * value),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(edge, 0, size.width, size.height),
        topLeft: Radius.circular(radius),
        bottomLeft: Radius.circular(radius),
      ),
      _shadow,
    );
  }

  /// Touches beside the page belong to the page underneath.
  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SlideBackdropPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.animation != animation;
}
