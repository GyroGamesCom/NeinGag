import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'viewer_motion.dart';
import 'zoom_geometry.dart';

/// A picture or video that can be enlarged where it is.
///
/// It rests with the whole picture visible. A double-tap zooms to the tapped
/// spot and back unless [onDoubleTap] is set, a pinch works at any time, and a zoomed picture pans with one
/// finger but never past its own edges. At rest every one-finger drag is left
/// to the page around it.
class ZoomableMedia extends StatefulWidget {
  const ZoomableMedia({
    super.key,
    required this.child,
    this.overlay,
    this.onTap,
    this.onDoubleTap,
    this.doubleTapToZoom = true,
    this.onZoomChanged,
  });

  /// Fills the available space and fits its picture into it (contain).
  final Widget child;

  /// Drawn on top without being zoomed, e.g. a play button. Its own taps are
  /// immediate because they never wait for a possible double-tap.
  final Widget? overlay;

  final VoidCallback? onTap;

  /// What a double-tap does instead of zooming, whatever [doubleTapToZoom] says.
  final VoidCallback? onDoubleTap;

  /// Off means a tap reacts at once, as nothing can follow it. Pinching works
  /// either way.
  final bool doubleTapToZoom;

  /// Called when the picture leaves or returns to its resting size. While it is
  /// zoomed the page should keep its own drags out of the way.
  final ValueChanged<bool>? onZoomChanged;

  @override
  State<ZoomableMedia> createState() => ZoomableMediaState();
}

@visibleForTesting
class ZoomableMediaState extends State<ZoomableMedia>
    with SingleTickerProviderStateMixin {
  static const _zoomDuration = Duration(milliseconds: 220);
  static const _glideDuration = Duration(milliseconds: 350);

  /// A pinch that ends this close to the resting size goes all the way back.
  static const _snapToRestScale = 1.08;

  final _mediaKey = GlobalKey();
  final ValueNotifier<ZoomView> _view = ValueNotifier(ZoomView.rest);
  late final AnimationController _motion = AnimationController(vsync: this)
    ..addListener(_onMotionTick);
  Curve _curve = Curves.linear;
  ZoomView _from = ZoomView.rest;
  ZoomView _to = ZoomView.rest;

  Size _region = Size.zero;
  double? _aspectRatio;
  double _pinchStart = 1;
  Offset _lastFocal = Offset.zero;
  Offset _doubleTapPosition = Offset.zero;

  /// Runs while a second tap would still make a double-tap with one that hit
  /// the overlay, and whether the latest tap was such a second one.
  Timer? _overlayTap;
  bool _followsOverlayTap = false;

  /// Whether fingers are moving the picture right now.
  bool _held = false;
  bool _zoomed = false;

  ZoomGeometry get _geometry =>
      ZoomGeometry(region: _region, mediaAspectRatio: _aspectRatio);

  @visibleForTesting
  ZoomView get view => _view.value;

  @override
  void dispose() {
    _overlayTap?.cancel();
    _motion.dispose();
    _view.dispose();
    super.dispose();
  }

  void _onMotionTick() {
    _view.value = _geometry.lerp(_from, _to, _curve.transform(_motion.value));
  }

  void _animateTo(ZoomView target, {Duration? duration, Curve? curve}) {
    _from = _view.value;
    _to = target;
    _curve = curve ?? Curves.easeOutCubic;
    if (ViewerMotion.reduceMotion(context)) {
      _motion.stop();
      _view.value = target;
    } else {
      _motion
        ..duration = duration ?? _zoomDuration
        ..forward(from: 0);
    }
    _setZoomed(target.isZoomed);
  }

  void _setZoomed(bool zoomed) {
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoomChanged?.call(zoomed);
  }

  void _onOverlayPointerUp(PointerUpEvent event) {
    _overlayTap?.cancel();
    _overlayTap = Timer(kDoubleTapTimeout, () {});
  }

  /// The overlay reacts to the first tap of a double-tap, and may be gone by the
  /// second one. That one must not count as a tap on the picture.
  void _onTap() {
    if (!_followsOverlayTap) widget.onTap?.call();
  }

  void _onDoubleTap() {
    final onDoubleTap = widget.onDoubleTap;
    if (onDoubleTap != null) {
      onDoubleTap();
    } else {
      _toggleZoom(_doubleTapPosition);
    }
  }

  void _toggleZoom(Offset focal) {
    _aspectRatio = _findAspectRatio();
    if (_zoomed) {
      _animateTo(ZoomView.rest);
      return;
    }
    final geometry = _geometry;
    _animateTo(
      geometry.clamp(
        geometry.zoomedAround(_view.value, focal, geometry.targetScale),
      ),
    );
  }

  void _onPinchStart(ScaleStartDetails details) {
    _held = true;
    _motion.stop();
    _aspectRatio = _findAspectRatio();
    _pinchStart = _geometry.unresist(_view.value.scale);
    _lastFocal = details.localFocalPoint;
  }

  void _onPinchUpdate(ScaleUpdateDetails details) {
    final geometry = _geometry;
    final scale = geometry.resist(_pinchStart * details.scale);
    final focal = details.localFocalPoint;
    // Zoom around where the fingers were, then follow where they went. Doing it
    // step by step means a picture held against its edge reacts at once when
    // the fingers turn around.
    var view = geometry.zoomedAround(_view.value, _lastFocal, scale);
    view = geometry.panned(view, focal - _lastFocal);
    _lastFocal = focal;
    _view.value = scale >= 1 ? geometry.clamp(view) : view;
  }

  void _onPinchEnd(ScaleEndDetails details) {
    // Another finger is still down and carries on.
    if (details.pointerCount == 0) _release(details.velocity.pixelsPerSecond);
  }

  /// The recognizer reports no end when the last finger of a pinch lifts
  /// without having moved on its own first.
  void _onPointersGone() {
    if (_held) _release(Offset.zero);
  }

  void _release(Offset velocity) {
    _held = false;
    final geometry = _geometry;
    final view = _view.value;
    if (view.scale < _snapToRestScale) {
      if (view != ZoomView.rest) _animateTo(ZoomView.rest);
      _setZoomed(false);
      return;
    }
    if (view.scale > geometry.maxScale) {
      _animateTo(
        geometry.clamp(
          geometry.zoomedAround(view, _lastFocal, geometry.maxScale),
        ),
      );
      return;
    }
    _setZoomed(true);
    if (velocity.distance < kMinFlingVelocity) return;
    // A decelerating curve starts at twice its average speed, so this distance
    // picks up exactly the finger's speed.
    final glide = velocity * (_glideDuration.inMilliseconds / 1000 / 2);
    _animateTo(
      geometry.clamp(geometry.panned(view, glide)),
      duration: _glideDuration,
      curve: Curves.decelerate,
    );
  }

  /// The proportions of the picture or video that is actually on screen, read
  /// from its render object so any image widget works. Null until it loads;
  /// panning is then limited by the whole area instead.
  double? _findAspectRatio() {
    double? ratio;
    void visit(RenderObject object) {
      if (object is RenderImage) {
        final image = object.image;
        if (image != null && image.height > 0) {
          ratio = image.width / image.height;
        }
      } else if (object is RenderAspectRatio) {
        ratio = object.aspectRatio;
        return;
      }
      object.visitChildren(visit);
    }

    final root = _mediaKey.currentContext?.findRenderObject();
    if (root != null) visit(root);
    return ratio;
  }

  @override
  Widget build(BuildContext context) {
    final slop =
        MediaQuery.maybeGestureSettingsOf(context)?.touchSlop ?? kTouchSlop;
    final overlay = widget.overlay;
    final doubleTaps = widget.onDoubleTap != null || widget.doubleTapToZoom;
    final zoomLabel = _zoomed ? 'Zoom out' : 'Zoom in';
    return RawGestureDetector(
      gestures: {
        _ZoomGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<_ZoomGestureRecognizer>(
              () => _ZoomGestureRecognizer(debugOwner: this),
              (recognizer) => recognizer
                // Scale recognizers wait for twice the slop before they pan.
                // Halving it makes a zoomed picture move as readily as a list.
                ..gestureSettings = DeviceGestureSettings(touchSlop: slop / 2)
                ..canPan = (() => _view.value.isZoomed)
                ..onStart = _onPinchStart
                ..onUpdate = _onPinchUpdate
                ..onEnd = _onPinchEnd
                ..onPointersGone = _onPointersGone,
            ),
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            customSemanticsActions: {
              CustomSemanticsAction(label: zoomLabel): () =>
                  _toggleZoom(_region.center(Offset.zero)),
            },
            // Not onTapDown: that only comes once a double-tap is ruled out.
            child: Listener(
              onPointerDown: (_) =>
                  _followsOverlayTap = _overlayTap?.isActive ?? false,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap == null ? null : _onTap,
                onDoubleTapDown: doubleTaps
                    ? (details) => _doubleTapPosition = details.localPosition
                    : null,
                onDoubleTap: doubleTaps ? _onDoubleTap : null,
                child: ClipRect(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      _region = constraints.biggest;
                      return ValueListenableBuilder<ZoomView>(
                        valueListenable: _view,
                        child: RepaintBoundary(
                          key: _mediaKey,
                          child: widget.child,
                        ),
                        builder: (context, view, child) {
                          final geometry = _geometry;
                          return Transform(
                            transform: geometry.matrixOf(
                              view.scale >= 1 ? geometry.clamp(view) : view,
                            ),
                            child: child,
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          if (overlay != null)
            Listener(onPointerUp: _onOverlayPointerUp, child: overlay),
        ],
      ),
    );
  }
}

/// Claims pinches the moment a second finger lands, and one-finger drags only
/// while there is something to pan. At rest a single finger is never taken from
/// the page's own swipes.
class _ZoomGestureRecognizer extends ScaleGestureRecognizer {
  _ZoomGestureRecognizer({super.debugOwner});

  bool Function() canPan = _never;

  /// Called whenever the last finger has left the screen.
  VoidCallback? onPointersGone;

  static bool _never() => false;

  @override
  void resolve(GestureDisposition disposition) {
    if (disposition == GestureDisposition.accepted &&
        pointerCount < 2 &&
        !canPan()) {
      return;
    }
    super.resolve(disposition);
  }

  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    if (event is PointerDownEvent && pointerCount >= 2) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    final callback = onPointersGone;
    if (callback != null) invokeCallback<void>('onPointersGone', callback);
  }
}
