import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/viewer/zoom_geometry.dart';
import 'package:neingag/ui/viewer/zoomable_media.dart';

void main() {
  group('ZoomGeometry', () {
    // A wide picture on a portrait screen is painted at 0,300 400x200.
    final wide = ZoomGeometry(
      region: const Size(400, 800),
      mediaAspectRatio: 2,
    );

    test('shows the whole picture at rest', () {
      expect(wide.media, const Rect.fromLTWH(0, 300, 400, 200));
      expect(wide.matrixOf(ZoomView.rest), Matrix4.identity());
    });

    test('zooms around the finger', () {
      const finger = Offset(100, 350);
      final view = wide.zoomedAround(ZoomView.rest, finger, 2.5);
      final painted = wide.translationOf(view) + finger * 2.5;

      expect(painted.dx, closeTo(finger.dx, 0.001));
      expect(painted.dy, closeTo(finger.dy, 0.001));
    });

    test('never shows more background than it has to', () {
      final view = wide.clamp(const ZoomView(2.5, Offset.zero));

      // Held at the left edge, and centred where it does not fill the screen.
      expect(view.center.dx, closeTo(0.2, 0.001));
      expect(view.center.dy, 0.5);
    });

    test('a long strip zooms until it fills the width', () {
      final strip = ZoomGeometry(
        region: const Size(400, 800),
        mediaAspectRatio: 0.1,
      );

      expect(wide.targetScale, ZoomGeometry.doubleTapScale);
      expect(strip.targetScale, closeTo(5, 0.001));
    });

    test('a pinch can be continued from beyond the limits', () {
      for (final scale in [0.4, 0.8, 1.0, 3.0, 8.0]) {
        expect(wide.unresist(wide.resist(scale)), closeTo(scale, 0.001));
      }
      expect(wide.resist(0.4), greaterThan(0.4));
      expect(wide.resist(8), lessThan(8));
    });
  });

  group('ZoomableMedia', () {
    late int taps;
    late List<bool> zoomChanges;

    setUp(() {
      taps = 0;
      zoomChanges = [];
    });

    Future<void> pumpMedia(
      WidgetTester tester, {
      bool doubleTapToZoom = true,
      VoidCallback? onDoubleTap,
      Widget? overlay,
      bool disableAnimations = false,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: disableAnimations),
              child: ZoomableMedia(
                doubleTapToZoom: doubleTapToZoom,
                onDoubleTap: onDoubleTap,
                overlay: overlay,
                onTap: () => taps++,
                onZoomChanged: zoomChanges.add,
                child: const ColoredBox(color: Colors.blue),
              ),
            ),
          ),
        ),
      );
    }

    ZoomView view(WidgetTester tester) =>
        tester.state<ZoomableMediaState>(find.byType(ZoomableMedia)).view;

    Future<void> doubleTap(WidgetTester tester) async {
      const spot = Offset(400, 300);
      await tester.tapAt(spot);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(spot);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('double-tap zooms in and out again', (tester) async {
      await pumpMedia(tester);
      expect(view(tester), ZoomView.rest);

      await doubleTap(tester);
      expect(view(tester).scale, closeTo(2.5, 0.001));

      await doubleTap(tester);
      expect(view(tester), ZoomView.rest);
      expect(zoomChanges, [true, false]);
      expect(taps, 0);
    });

    testWidgets('jumps to the zoom when animations are off', (tester) async {
      await pumpMedia(tester, disableAnimations: true);

      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(400, 300));

      expect(view(tester).scale, closeTo(2.5, 0.001));
      await tester.pump(kDoubleTapTimeout);
    });

    testWidgets('without double-tap zoom every tap counts at once', (
      tester,
    ) async {
      await pumpMedia(tester, doubleTapToZoom: false);

      await tester.tapAt(const Offset(400, 300));
      expect(taps, 1);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(400, 300));
      expect(taps, 2);
      await tester.pump(const Duration(milliseconds: 300));
      expect(view(tester), ZoomView.rest);
    });

    testWidgets('a double-tap can do something else', (tester) async {
      var doubleTaps = 0;
      await pumpMedia(
        tester,
        doubleTapToZoom: false,
        onDoubleTap: () => doubleTaps++,
      );

      await doubleTap(tester);

      expect(doubleTaps, 1);
      expect(taps, 0);
      expect(view(tester), ZoomView.rest);
    });

    testWidgets('a tap right after one on the overlay does not count', (
      tester,
    ) async {
      var overlayTaps = 0;
      await pumpMedia(
        tester,
        onDoubleTap: () {},
        overlay: Align(
          alignment: Alignment.topLeft,
          child: GestureDetector(
            onTap: () => overlayTaps++,
            child: const ColoredBox(
              color: Colors.red,
              child: SizedBox.square(dimension: 80),
            ),
          ),
        ),
      );

      await tester.tapAt(const Offset(40, 40));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(kDoubleTapTimeout);
      expect(overlayTaps, 1);
      expect(taps, 0);

      await tester.tapAt(const Offset(400, 300));
      await tester.pump(kDoubleTapTimeout);
      expect(taps, 1);
    });

    testWidgets('a pinch zooms, and one that shrinks springs back', (
      tester,
    ) async {
      await pumpMedia(tester, doubleTapToZoom: false);

      Future<void> pinch(double from, double to) async {
        final left = await tester.startGesture(Offset(400 - from, 300));
        final right = await tester.startGesture(Offset(400 + from, 300));
        await left.moveBy(Offset(from - to, 0));
        await right.moveBy(Offset(to - from, 0));
        // Both fingers leave without moving any further.
        await right.up();
        await left.up();
        await tester.pump();
      }

      await pinch(60, 120);
      expect(view(tester).scale, closeTo(2, 0.001));
      expect(zoomChanges, [true]);

      await pinch(200, 40);
      expect(zoomChanges, [true, false]);
      await tester.pump(const Duration(milliseconds: 300));
      expect(view(tester), ZoomView.rest);
      expect(taps, 0);
    });

    testWidgets('a zoomed picture pans up to its edge', (tester) async {
      await pumpMedia(tester);

      // At rest a finger has nothing to pan.
      await tester.dragFrom(const Offset(400, 300), const Offset(-120, 0));
      expect(view(tester), ZoomView.rest);

      await doubleTap(tester);
      await tester.dragFrom(const Offset(400, 300), const Offset(-120, 0));
      // The first 20 px are the touch slop; 800 px wide at 2.5x.
      expect(view(tester).center.dx, closeTo(0.5 + 100 / 2000, 0.001));

      await tester.dragFrom(const Offset(700, 300), const Offset(-3000, 0));
      expect(view(tester).center.dx, closeTo(0.8, 0.001));
      await tester.pump(kDoubleTapTimeout);
    });
  });
}
