import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

/// Horizontal geometry of a comment thread drawn [width] wide.
///
/// Every nesting level adds one thin guide line and shifts the row by [step].
/// Once a row would start past [_maxInsetFraction] of the width the shift
/// stops, so a chain fifteen replies deep still leaves a phone a readable line
/// of text.
class ThreadLayout {
  const ThreadLayout(this.width);

  final double width;

  /// Space between the screen edge and the rows.
  static const edge = 12.0;

  /// Space above a row's avatar and header.
  static const rowPadding = 6.0;

  /// Space between an avatar and the text next to it.
  static const avatarGap = 8.0;

  static const guideWidth = 1.5;

  static const _rootAvatarRadius = 15.0;
  static const _replyAvatarRadius = 10.0;

  /// Room between a guide line and the avatars that branch off it.
  static const _guideGap = 8.0;

  /// Indentation added by each level below the first reply.
  static const step = _replyAvatarRadius + _guideGap;

  static const _firstReplyInset = edge + _rootAvatarRadius + _guideGap;
  static const _maxInsetFraction = 0.36;

  /// Depth from which the body moves underneath the avatar instead of next to
  /// it, trading the avatar column for text width.
  static const _inlineAvatarDepth = 4;

  static double avatarRadius(int depth) =>
      depth == 0 ? _rootAvatarRadius : _replyAvatarRadius;

  static bool avatarInline(int depth) => depth >= _inlineAvatarDepth;

  /// The deepest level that still gets its own indentation.
  int get maxDepth {
    final room = width * _maxInsetFraction - _firstReplyInset;
    return room <= 0 ? 1 : 1 + room ~/ step;
  }

  /// Left edge of the avatar and text of a row at [depth].
  double contentLeft(int depth) {
    final visible = math.min(depth, maxDepth);
    return visible == 0 ? edge : _firstReplyInset + step * (visible - 1);
  }

  /// Centre of the guide line in [lane], which hangs below the avatars of the
  /// comments at that depth.
  double guideX(int lane) => contentLeft(lane) + avatarRadius(lane);

  /// Whether a row at [depth] shows the start of its own guide line below its
  /// avatar. It only does while the replies continue the line in the same lane
  /// and the avatar has a column of its own.
  bool startsGuide(int depth) => !avatarInline(depth) && depth < maxDepth;

  /// The ancestors that get a guide line next to a row, outermost first.
  ///
  /// Past [maxDepth] there are more ancestors than lanes. The innermost lane
  /// then always belongs to the comment being answered, because that is the
  /// branch a reader most likely wants to close.
  List<CommentTreeNode> guidesFor(List<CommentTreeNode> ancestors) {
    if (ancestors.length <= maxDepth) return ancestors;
    return [...ancestors.take(maxDepth - 1), ancestors.last];
  }

  /// The lane a tap at [dx] belongs to. The gutter is split half way between
  /// neighbouring lines, so every tap reaches the line closest to it.
  int laneAt(double dx, int lanes) {
    for (var lane = 0; lane < lanes - 1; lane++) {
      if (dx < (guideX(lane) + guideX(lane + 1)) / 2) return lane;
    }
    return lanes - 1;
  }

  static const _guideHues = [
    Color(0xFF8A8A99),
    Color(0xFF5A63E8),
    Color(0xFF1FA39B),
    Color(0xFFD98A1F),
    Color(0xFFC2549C),
    Color(0xFF5E9E3A),
  ];

  /// Colour of the guide line that belongs to a comment at [depth]. Mixing the
  /// hue into the surface keeps the lines quiet in both themes.
  static Color guideColor(ColorScheme scheme, int depth) {
    final strength = scheme.brightness == Brightness.dark ? 0.55 : 0.45;
    return Color.alphaBlend(
      _guideHues[depth % _guideHues.length].withValues(alpha: strength),
      scheme.surface,
    );
  }
}
