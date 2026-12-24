import 'package:flutter/material.dart';

/// Connects a scrolling list to whatever contains it, so one uninterrupted drag
/// can scroll the list to its top and then move the container.
class StageScrollLink {
  const StageScrollLink({required this.consume, required this.isEngaged});

  /// Offers the container a user drag of [offset] logical pixels, positive when
  /// the finger moves down. Returns the part left for the list to scroll.
  final double Function(ScrollMetrics metrics, double offset) consume;

  /// Whether the drag has moved the container. Letting go then settles the
  /// container instead of flinging the list.
  final ValueGetter<bool> isEngaged;
}

/// Gives the lists below it [StageScrollPhysics]. There is no overscroll effect
/// because pulling past the top is what moves the container.
class StageScrollBehavior extends MaterialScrollBehavior {
  const StageScrollBehavior(this.link);

  final StageScrollLink link;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final platform = super.getScrollPhysics(context);
    // A text field scrolls its own text and must not drag the container along.
    if (context.findAncestorWidgetOfExactType<EditableText>() != null) {
      return platform;
    }
    return StageScrollPhysics(link: link, parent: platform);
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  bool shouldNotify(StageScrollBehavior oldDelegate) =>
      oldDelegate.link != link;
}

/// Stops at the list's edges and hands the rest of a drag to a
/// [StageScrollLink]. Flings keep the platform's own deceleration.
class StageScrollPhysics extends ClampingScrollPhysics {
  const StageScrollPhysics({required this.link, super.parent});

  final StageScrollLink link;

  @override
  StageScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      StageScrollPhysics(link: link, parent: buildParent(ancestor));

  /// Even a list too short to scroll can be pulled down.
  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.axis == Axis.vertical || super.shouldAcceptUserOffset(position);

  /// The framework calls this exactly once for every movement of the finger.
  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final remaining = position.axis == Axis.vertical
        ? link.consume(position, offset)
        : offset;
    // Platform physics assert that there is something left to apply.
    if (remaining == 0) return 0;
    return super.applyPhysicsToUserOffset(position, remaining);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final platform = parent;
    if (platform == null || position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    if (link.isEngaged() ||
        (velocity < 0 && position.pixels <= position.minScrollExtent) ||
        (velocity > 0 && position.pixels >= position.maxScrollExtent)) {
      return null;
    }
    return platform.createBallisticSimulation(position, velocity);
  }
}
