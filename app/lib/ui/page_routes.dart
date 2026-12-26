import 'package:flutter/widgets.dart';

import 'viewer/interactive_pop_route.dart';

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
///
/// [transition] describes how the viewer opens and how it closes with a back
/// button. The viewer's own gestures move it off the screen directly instead,
/// see [InteractivePopRoute].
class PostDetailRoute<T> extends PageRoute<T> with InteractivePopRoute<T> {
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

  /// Has the page underneath laid out although this one hides it, so it can get
  /// ready to be seen again. The navigator normally skips a hidden page, so this
  /// is only meant for a few frames at a time.
  void layOutBelow({required bool enabled}) {
    // While this page is moving, the one underneath is laid out anyway.
    if (!isActive || !animation!.isCompleted) return;
    overlayEntries.first.opaque = !enabled;
  }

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
    return InteractivePopTransition(
      route: this,
      animation: animation,
      builder: (context, animation, gesture, child) => _PostDetailMotion(
        animation: animation,
        transition: transition,
        // The thrown picture is the motion; the page around it only fades.
        fadeOnly: gesture == InteractivePop.drop,
        child: child,
      ),
      child: child,
    );
  }
}

/// The viewer's own enter and exit motion.
///
/// Every transition uses the same widgets with different values, so nothing
/// below is ever moved to another place in the tree.
class _PostDetailMotion extends StatefulWidget {
  const _PostDetailMotion({
    required this.animation,
    required this.transition,
    required this.fadeOnly,
    required this.child,
  });

  final Animation<double> animation;
  final PostDetailTransition transition;
  final bool fadeOnly;
  final Widget child;

  @override
  State<_PostDetailMotion> createState() => _PostDetailMotionState();
}

class _PostDetailMotionState extends State<_PostDetailMotion> {
  late CurvedAnimation _fade;
  late CurvedAnimation _movement;

  @override
  void initState() {
    super.initState();
    _createCurves();
  }

  @override
  void didUpdateWidget(_PostDetailMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation == widget.animation &&
        oldWidget.transition == widget.transition) {
      return;
    }
    _disposeCurves();
    _createCurves();
  }

  @override
  void dispose() {
    _disposeCurves();
    super.dispose();
  }

  void _createCurves() {
    final (begin, end) = switch (widget.transition) {
      // The photo itself is flown by a Hero; the viewer only fades in
      // underneath it so both stay in sync and the hero rect is not distorted
      // by a route-level scale.
      PostDetailTransition.media => (0.05, 0.9),
      // The sheet is solid early on the way in and gone before it stops on the
      // way out, so it never blinks away while it is still visible.
      PostDetailTransition.comments => (0.0, 0.6),
      PostDetailTransition.standard => (0.0, 0.78),
    };
    _fade = CurvedAnimation(
      parent: widget.animation,
      curve: Interval(begin, end, curve: Curves.easeOut),
      reverseCurve: Interval(begin, end, curve: Curves.easeIn),
    );
    _movement = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  void _disposeCurves() {
    _fade.dispose();
    _movement.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rises =
        widget.transition == PostDetailTransition.comments && !widget.fadeOnly;
    final grows =
        widget.transition == PostDetailTransition.standard && !widget.fadeOnly;
    return SlideTransition(
      position: _movement.drive(
        Tween(begin: Offset(0, rises ? 0.12 : 0), end: Offset.zero),
      ),
      child: FadeTransition(
        opacity: _fade,
        child: ScaleTransition(
          scale: _movement.drive(Tween(begin: grows ? 0.94 : 1, end: 1)),
          child: AnimatedBuilder(
            animation: _movement,
            child: widget.child,
            builder: (context, child) {
              final radius = rises ? 24 * (1 - _movement.value) : 0.0;
              return ClipRRect(
                clipBehavior: radius > 0 ? Clip.antiAlias : Clip.none,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(radius),
                ),
                child: child,
              );
            },
          ),
        ),
      ),
    );
  }
}
