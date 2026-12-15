import 'package:flutter/cupertino.dart';

/// A page route that shows the next screen immediately instead of sliding in
/// from the side. The iOS back-swipe gesture is still available.
class InstantPageRoute<T> extends CupertinoPageRoute<T> {
  InstantPageRoute({required super.builder, super.title, super.settings});

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;
}

/// How the post detail viewer enters and leaves the screen.
enum PostDetailTransition {
  /// A shared photo expands from the feed card into the viewer while the
  /// viewer fades in underneath it. On the way back the photo collapses into
  /// the feed card again.
  media,

  /// The comments view rises from the bottom like a sheet, with rounded top
  /// corners that flatten as it settles into place.
  comments,

  /// A gentle fade and scale used when there is no shared photo to fly (for
  /// example videos, notifications and profile comments).
  standard,
}

/// Route for [PostDetailPage] with Reddit-like motion instead of an instant
/// screen change.
class PostDetailRoute<T> extends PageRoute<T> {
  PostDetailRoute({
    required this.builder,
    this.transition = PostDetailTransition.standard,
    super.settings,
  });

  final WidgetBuilder builder;
  final PostDetailTransition transition;

  static const mediaDuration = Duration(milliseconds: 360);
  static const commentsDuration = Duration(milliseconds: 340);
  static const standardDuration = Duration(milliseconds: 300);
  static const reverseDuration = Duration(milliseconds: 280);
  static const commentsReverseDuration = Duration(milliseconds: 260);

  @override
  Duration get transitionDuration => switch (transition) {
    PostDetailTransition.media => mediaDuration,
    PostDetailTransition.comments => commentsDuration,
    PostDetailTransition.standard => standardDuration,
  };

  @override
  Duration get reverseTransitionDuration => switch (transition) {
    PostDetailTransition.comments => commentsReverseDuration,
    _ => reverseDuration,
  };

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  bool get opaque => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    switch (transition) {
      case PostDetailTransition.media:
        // The photo itself is flown by a Hero; the viewer only fades in
        // underneath it so both stay in sync and the hero rect is not
        // distorted by a route-level scale.
        final opacity = CurvedAnimation(
          parent: animation,
          curve: const Interval(0.05, 0.9, curve: Curves.easeOut),
          reverseCurve: const Interval(0.05, 0.9, curve: Curves.easeIn),
        );
        return FadeTransition(opacity: opacity, child: child);

      case PostDetailTransition.comments:
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final position = Tween<Offset>(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(curved);
        final opacity = Tween<double>(begin: 0.72, end: 1.0).animate(curved);
        final radius = Tween<double>(begin: 24.0, end: 0.0).animate(curved);
        return SlideTransition(
          position: position,
          child: FadeTransition(
            opacity: opacity,
            child: AnimatedBuilder(
              animation: radius,
              builder: (context, content) => ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(radius.value),
                ),
                child: content,
              ),
              child: child,
            ),
          ),
        );

      case PostDetailTransition.standard:
        final opacity = CurvedAnimation(
          parent: animation,
          curve: const Interval(0.0, 0.78, curve: Curves.easeOut),
          reverseCurve: const Interval(0.0, 0.78, curve: Curves.easeIn),
        );
        final scale = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: opacity,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(scale),
            child: child,
          ),
        );
    }
  }
}
