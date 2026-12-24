import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/widgets.dart';

/// Which part of a picture is on screen: how much it is enlarged, and the
/// point of the picture (as a fraction of its size) in the middle of the area
/// that shows it.
///
/// Describing the view this way keeps it meaningful while that area changes
/// size, e.g. when the split view grows to full screen or the phone rotates.
@immutable
class ZoomView {
  const ZoomView(this.scale, this.center);

  /// The whole picture, as the viewer first shows it.
  static const rest = ZoomView(1, Offset(0.5, 0.5));

  /// Anything above this is treated as zoomed in.
  static const zoomedScale = 1.01;

  final double scale;
  final Offset center;

  bool get isZoomed => scale > zoomedScale;

  @override
  bool operator ==(Object other) =>
      other is ZoomView && other.scale == scale && other.center == center;

  @override
  int get hashCode => Object.hash(scale, center);

  @override
  String toString() => 'ZoomView($scale, $center)';
}

/// The arithmetic behind [ZoomView] for a picture of [mediaAspectRatio] fitted
/// into [region].
@immutable
class ZoomGeometry {
  ZoomGeometry({required this.region, double? mediaAspectRatio})
    : media = _fit(region, mediaAspectRatio);

  /// Zoom a double-tap goes to for ordinary pictures.
  static const doubleTapScale = 2.5;

  final Size region;

  /// Where the unzoomed picture is painted inside [region].
  final Rect media;

  static Rect _fit(Size region, double? aspectRatio) {
    final whole = Offset.zero & region;
    if (region.isEmpty || aspectRatio == null || aspectRatio <= 0) return whole;
    final size = applyBoxFit(
      BoxFit.contain,
      Size(aspectRatio, 1),
      region,
    ).destination;
    return Alignment.center.inscribe(size, whole);
  }

  /// The double-tap target. A long comic strip is only a sliver at rest, so it
  /// zooms until it fills the width.
  double get targetScale {
    if (media.width <= 0) return doubleTapScale;
    return (region.width / media.width).clamp(doubleTapScale, 10.0);
  }

  double get maxScale => math.max(5, targetScale * 1.5);

  /// Where the region's top-left corner of the enlarged picture is painted.
  Offset translationOf(ZoomView view) {
    final point = Offset(
      media.left + media.width * view.center.dx,
      media.top + media.height * view.center.dy,
    );
    return region.center(Offset.zero) - point * view.scale;
  }

  ZoomView viewFor(double scale, Offset translation) {
    final point = (region.center(Offset.zero) - translation) / scale;
    return ZoomView(
      scale,
      Offset(
        media.width > 0 ? (point.dx - media.left) / media.width : 0.5,
        media.height > 0 ? (point.dy - media.top) / media.height : 0.5,
      ),
    );
  }

  Matrix4 matrixOf(ZoomView view) {
    final translation = translationOf(view);
    return Matrix4.identity()
      ..setEntry(0, 0, view.scale)
      ..setEntry(1, 1, view.scale)
      ..setEntry(0, 3, translation.dx)
      ..setEntry(1, 3, translation.dy);
  }

  /// Keeps the picture's edges at or beyond the region's edges, and centres it
  /// along an axis it does not fill.
  ZoomView clamp(ZoomView view) {
    double axis(double center, double region, double media) {
      final visible = media > 0 ? region / (media * view.scale) : 1.0;
      if (visible >= 1) return 0.5;
      return center.clamp(visible / 2, 1 - visible / 2);
    }

    return ZoomView(
      view.scale,
      Offset(
        axis(view.center.dx, region.width, media.width),
        axis(view.center.dy, region.height, media.height),
      ),
    );
  }

  /// Changes the zoom to [scale] while whatever is under [focal] stays there.
  ZoomView zoomedAround(ZoomView view, Offset focal, double scale) {
    final point = (focal - translationOf(view)) / view.scale;
    return viewFor(scale, focal - point * scale);
  }

  ZoomView panned(ZoomView view, Offset delta) =>
      viewFor(view.scale, translationOf(view) + delta);

  /// Interpolates on screen rather than between view centres, so a double-tap
  /// zooms straight at the finger instead of along a curve.
  ZoomView lerp(ZoomView from, ZoomView to, double t) {
    if (t >= 1) return to;
    return viewFor(
      lerpDouble(from.scale, to.scale, t)!,
      Offset.lerp(translationOf(from), translationOf(to), t)!,
    );
  }

  static const _shrinkResistance = 0.5;
  static const _growResistance = 0.3;

  /// Lets a pinch pull past the smallest and largest zoom, but with growing
  /// reluctance.
  double resist(double scale) {
    if (scale < 1) return 1 - (1 - math.max(0, scale)) * _shrinkResistance;
    if (scale <= maxScale) return scale;
    return maxScale + (scale - maxScale) * _growResistance;
  }

  /// The pinch that [resist] turns into [scale], used to continue a pinch from
  /// a picture that is already past its limits.
  double unresist(double scale) {
    if (scale < 1) return 1 - (1 - scale) / _shrinkResistance;
    if (scale <= maxScale) return scale;
    return maxScale + (scale - maxScale) / _growResistance;
  }
}
