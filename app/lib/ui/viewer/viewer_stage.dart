import 'dart:ui';

import 'viewer_motion.dart';

/// The three ways to look at a post. Their index is their position on the
/// continuous scale the viewer animates along, so 0.5 is halfway between the
/// full-screen media and the split view.
enum ViewerStage {
  /// Photo/video fills the screen, comments are hidden.
  media,

  /// Media on top, comments underneath.
  split,

  /// Comments fill the screen, media is hidden.
  comments;

  double get position => index.toDouble();
}

/// Converts between a stage position and the height the media gets there.
class StageGeometry {
  const StageGeometry({required this.bodyHeight, required this.splitHeight});

  /// Lays the stages out in [bodyHeight], the space left above a keyboard that
  /// is [keyboard] high. The split view makes room for typing in step with the
  /// keyboard instead of jumping once it is there.
  factory StageGeometry.fit({
    required double bodyHeight,
    required double keyboard,
  }) {
    final resting = ((bodyHeight + keyboard) * 0.44).clamp(180.0, 470.0);
    final typing = (keyboard / _fullKeyboard).clamp(0.0, 1.0);
    return StageGeometry(
      bodyHeight: bodyHeight,
      splitHeight: lerpDouble(
        resting,
        _typingMediaHeight,
        typing,
      )!.clamp(0.0, bodyHeight),
    );
  }

  /// Any on-screen keyboard is at least this high once it is fully up.
  static const _fullKeyboard = 200.0;
  static const _typingMediaHeight = 120.0;

  final double bodyHeight;

  /// Height of the media in the split view.
  final double splitHeight;

  double mediaHeight(double position) => position <= 1
      ? lerpDouble(bodyHeight, splitHeight, position)!
      : lerpDouble(splitHeight, 0, position - 1)!;

  double _positionAt(double mediaHeight) {
    if (mediaHeight >= splitHeight) {
      final range = bodyHeight - splitHeight;
      return range <= 0 ? 1 : ((bodyHeight - mediaHeight) / range).clamp(0, 1);
    }
    return 1 + ((splitHeight - mediaHeight) / splitHeight).clamp(0, 1);
  }

  /// Where the stage ends up after a finger moved it by [dy], so the edge
  /// between media and comments stays exactly under the finger.
  double dragged(double position, double dy) =>
      _positionAt(mediaHeight(position) + dy);

  /// How many logical pixels one unit of position spans around [position].
  double extentAt(double position) =>
      position <= 1 ? bodyHeight - splitHeight : splitHeight;
}

/// Picks the stage a released drag comes to rest at. [velocity] is the finger's
/// vertical speed in logical px/s, positive downwards (towards the media).
///
/// Full-screen media opens the comments full screen as well; the split view is
/// a stop on the way back from there.
ViewerStage settledStage({
  required ViewerStage from,
  required double position,
  required double velocity,
}) {
  const threshold = 0.25;
  if (from == ViewerStage.media) {
    final opens =
        velocity < -ViewerMotion.flingVelocity ||
        (velocity <= ViewerMotion.flingVelocity && position > threshold);
    return opens ? ViewerStage.comments : ViewerStage.media;
  }
  final int target;
  if (velocity < -ViewerMotion.flingVelocity) {
    target = position.floor() + 1;
  } else if (velocity > ViewerMotion.flingVelocity) {
    target = position.ceil() - 1;
  } else {
    final moved = position - from.position;
    if (moved.abs() >= 1) {
      target = position.round();
    } else if (moved.abs() > threshold) {
      target = from.index + moved.sign.toInt();
    } else {
      target = from.index;
    }
  }
  return ViewerStage.values[target.clamp(0, ViewerStage.values.length - 1)];
}
