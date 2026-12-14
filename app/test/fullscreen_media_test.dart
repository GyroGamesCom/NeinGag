import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/fullscreen_media_page.dart';
import 'package:provider/provider.dart';

class _FakeAppState extends AppState {
  _FakeAppState(this._settings);

  final SettingsStore _settings;

  @override
  SettingsStore get settings => _settings;
}

void main() {
  Post photo(String id, {String title = ''}) => Post.fromJson({
    'id': id,
    'type': 'Photo',
    'title': title,
    'images': {
      'image700': {'url': 'https://example.com/$id.jpg'},
    },
  });

  Post video(String id) => Post.fromJson({
    'id': id,
    'type': 'Animated',
    'images': {
      'image700': {'url': 'https://example.com/$id.jpg'},
      'image700sv': {'url': 'https://example.com/$id.mp4'},
    },
  });

  Post text(String id) => Post.fromJson({'id': id, 'type': 'Text'});

  /// Mounts the viewer with the swipe setting and collects the posts it
  /// moved to through [onIndexChanged].
  Future<List<int>> pumpViewer(
    WidgetTester tester,
    List<Post> posts, {
    bool swipeNextPost = true,
    bool showOverlay = false,
    double? initialScale,
  }) async {
    final changes = <int>[];
    final settings = SettingsStore()..swipeNextPost = swipeNextPost;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings),
        child: MaterialApp(
          home: FullscreenMediaPage(
            posts: posts,
            showOverlay: showOverlay,
            initialScale: initialScale,
            onIndexChanged: changes.add,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return changes;
  }

  Offset viewerCenter(WidgetTester tester) =>
      tester.getCenter(find.byType(FullscreenMediaPage));

  Future<void> swipeLeft(WidgetTester tester) async {
    await tester.dragFrom(viewerCenter(tester), const Offset(-140, 0));
    await tester.pump(const Duration(milliseconds: 100));
  }

  test('keeps only photo, video and GIF posts in feed order', () {
    final posts = [photo('a'), text('b'), video('c'), text('d')];

    final media = fullscreenMediaPosts(posts);

    expect(media.map((p) => p.id), ['a', 'c']);
  });

  test('finds the next media post, skipping text-only posts', () {
    final posts = [photo('a'), text('b'), video('c'), text('d')];

    expect(nextMediaPostIndex(posts, 0), 2);
    expect(nextMediaPostIndex(posts, 2), isNull);
    expect(nextMediaPostIndex(posts, 3), isNull);
  });

  testWidgets('each swipe moves to the next post', (tester) async {
    final changes = await pumpViewer(tester, [
      photo('a'),
      photo('b'),
      photo('c'),
      photo('d'),
    ]);

    await swipeLeft(tester);
    await swipeLeft(tester);
    await swipeLeft(tester);

    expect(changes, [1, 2, 3]);
  });

  testWidgets('does not swipe when the setting is off', (tester) async {
    final changes = await pumpViewer(tester, [
      photo('a'),
      photo('b'),
    ], swipeNextPost: false);

    await swipeLeft(tester);

    expect(changes, isEmpty);
  });

  testWidgets('does not swipe while the photo is zoomed in', (tester) async {
    final changes = await pumpViewer(tester, [photo('a'), photo('b')]);
    final center = viewerCenter(tester);

    // Pinch out from the resting 1.3x zoom.
    final first = await tester.startGesture(center - const Offset(40, 0));
    final second = await tester.startGesture(center + const Offset(40, 0));
    await tester.pump();
    await first.moveBy(const Offset(-120, 0));
    await second.moveBy(const Offset(120, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump(const Duration(milliseconds: 100));

    await swipeLeft(tester);

    expect(changes, isEmpty);
  });

  testWidgets('swipes again once the photo is zoomed back out', (tester) async {
    final changes = await pumpViewer(tester, [photo('a'), photo('b')]);
    final center = viewerCenter(tester);

    final first = await tester.startGesture(center - const Offset(40, 0));
    final second = await tester.startGesture(center + const Offset(40, 0));
    await tester.pump();
    await first.moveBy(const Offset(-120, 0));
    await second.moveBy(const Offset(120, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump(const Duration(milliseconds: 100));

    // Double-tap returns to the resting scale. Pump the started ticker and
    // then the 170 ms animation.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 60));

    await swipeLeft(tester);

    expect(changes, [1]);
  });

  testWidgets('double-tap on the fullscreen photo zooms in further', (
    tester,
  ) async {
    final changes = await pumpViewer(tester, [photo('a'), photo('b')]);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(controller.value.getMaxScaleOnAxis(), closeTo(1.3, 0.01));

    final center = viewerCenter(tester);
    Future<void> doubleTap() async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 60));
    }

    await doubleTap();

    expect(controller.value.getMaxScaleOnAxis(), closeTo(2.6, 0.01));
    expect(find.byType(FullscreenMediaPage), findsOneWidget);

    // Tapping again returns to the resting zoom and restores swiping.
    await doubleTap();
    expect(controller.value.getMaxScaleOnAxis(), closeTo(1.3, 0.01));
    await swipeLeft(tester);
    expect(changes, [1]);
  });

  Future<List<int>> openPushedViewer(
    WidgetTester tester,
    List<Post> posts,
  ) async {
    final changes = <int>[];
    final settings = SettingsStore()..swipeNextPost = true;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FullscreenMediaPage(
                        posts: posts,
                        onIndexChanged: changes.add,
                      ),
                    ),
                  ),
                  child: const Text('open viewer'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open viewer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    return changes;
  }

  testWidgets('swipe down closes the viewer only when not zoomed in', (
    tester,
  ) async {
    await openPushedViewer(tester, [photo('a')]);
    final center = viewerCenter(tester);

    // Zoomed in: a downward drag pans the picture instead of closing.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.dragFrom(center, const Offset(0, 140));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FullscreenMediaPage), findsOneWidget);

    // Double-tap back out, then swipe down to leave the viewer.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.dragFrom(center, const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(find.byType(FullscreenMediaPage), findsNothing);
  });

  testWidgets('zooming out manually restores swiping and swipe down', (
    tester,
  ) async {
    final changes = await openPushedViewer(tester, [photo('a'), photo('b')]);
    final center = viewerCenter(tester);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;

    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.value.getMaxScaleOnAxis(), closeTo(2.6, 0.01));

    final first = await tester.startGesture(center - const Offset(100, 0));
    final second = await tester.startGesture(center + const Offset(100, 0));
    await tester.pump();
    await first.moveBy(const Offset(110, 0));
    await second.moveBy(const Offset(-110, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.value.getMaxScaleOnAxis(), lessThan(1.4));

    await swipeLeft(tester);
    expect(changes, [1]);
    await tester.dragFrom(center, const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(find.byType(FullscreenMediaPage), findsNothing);
  });

  testWidgets('the resting zoomed photo can be panned', (tester) async {
    await pumpViewer(tester, [photo('a'), photo('b')]);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    final before = controller.value.getTranslation();

    await tester.dragFrom(viewerCenter(tester), const Offset(24, 24));
    await tester.pump(const Duration(milliseconds: 100));

    final after = controller.value.getTranslation();
    expect(after.x, greaterThan(before.x));
    expect(after.y, greaterThan(before.y));
  });

  testWidgets(
    'an initially zoomed photo can be panned and double-tap exits zoom',
    (tester) async {
      await pumpViewer(tester, [
        photo('a'),
      ], initialScale: FullscreenMediaPage.zoomedPhotoScale);
      final controller = tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      expect(controller.value.getMaxScaleOnAxis(), closeTo(2.6, 0.01));
      final before = controller.value.getTranslation();

      final center = viewerCenter(tester);
      await tester.dragFrom(center, const Offset(40, 40));
      await tester.pump(const Duration(milliseconds: 100));
      final after = controller.value.getTranslation();
      expect(after.x, greaterThan(before.x));
      expect(after.y, greaterThan(before.y));

      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.3, 0.01));
    },
  );

  testWidgets('overlay title wraps instead of being truncated', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const title =
        'A very long post title that should wrap across several lines in the '
        'fullscreen overlay so every word stays readable instead of being cut '
        'off with an ellipsis';
    await pumpViewer(tester, [photo('a', title: title)], showOverlay: true);

    final text = tester.widget<Text>(find.text(title));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.getSize(find.text(title)).height, greaterThan(30));
    expect(tester.takeException(), isNull);
  });
}
