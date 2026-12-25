import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// The shared feel of every viewer gesture: how a released page, picture or
/// stage settles, and what counts as a fling.
abstract final class ViewerMotion {
  /// Release speed (logical px/s) that completes a gesture no matter how far
  /// the finger has travelled.
  static const flingVelocity = 650.0;

  /// The same for swiping back. It is the most frequent gesture and a mistaken
  /// one costs little, so a light flick is enough.
  static const swipeFlingVelocity = 300.0;

  /// How far such a swipe goes, on top of the touch slop, before it completes by
  /// itself with the finger still down.
  static const swipeDistance = 40.0;

  /// The same for swiping to the next post. There is no way back to the post it
  /// leaves, so it takes a clearly deliberate swipe.
  static const nextPostDistance = 100.0;

  /// How far a quick flick has to go to open the next post, and how fast.
  static const nextPostFlingDistance = 50.0;
  static const nextPostFlingVelocity = 700.0;

  /// Release speed back towards the start that cancels a gesture even when it
  /// already crossed its distance threshold.
  static const counterFlingVelocity = 250.0;

  /// Critically damped, so nothing bounces unless it was thrown hard.
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
  );

  /// Settles within a frame or two for people who turned animations off.
  static final _instantSpring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 60000,
  );

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// A spring that carries on with the finger's [velocity]. [unitsPerPixel]
  /// converts a logical pixel into the units being animated, so every gesture
  /// comes to rest once the remaining movement is no longer visible.
  static Simulation settle({
    required double from,
    required double to,
    required double velocity,
    required double unitsPerPixel,
    bool reduceMotion = false,
  }) {
    return SpringSimulation(
      reduceMotion ? _instantSpring : _spring,
      from,
      to,
      velocity,
      snapToEnd: true,
      tolerance: Tolerance(
        distance: unitsPerPixel,
        velocity: 20 * unitsPerPixel,
      ),
    );
  }

  /// Resistance for a drag that leads nowhere: it follows the finger at first
  /// and stops short of a quarter of [extent].
  static double rubberBand(double distance, double extent) {
    if (extent <= 0) return 0;
    final limit = extent * 0.25;
    return limit * (1 - 1 / (distance * 0.55 / limit + 1));
  }
}
