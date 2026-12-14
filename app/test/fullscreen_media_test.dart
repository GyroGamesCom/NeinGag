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
    await pumpViewer(tester, [photo('a')]);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(controller.value.getMaxScaleOnAxis(), closeTo(1.3, 0.01));

    final center = viewerCenter(tester);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 60));

    expect(controller.value.getMaxScaleOnAxis(), closeTo(2.6, 0.01));
    expect(find.byType(FullscreenMediaPage), findsOneWidget);
  });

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
