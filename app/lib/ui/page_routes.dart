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
