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
  Post photo(String id) => Post.fromJson({
    'id': id,
    'type': 'Photo',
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
  }) async {
    final changes = <int>[];
    final settings = SettingsStore()..swipeNextPost = swipeNextPost;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings),
        child: MaterialApp(
          home: FullscreenMediaPage(
            posts: posts,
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
    final changes = await pumpViewer(
      tester,
      [photo('a'), photo('b')],
      swipeNextPost: false,
    );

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

    // Double-tap zooms back to the resting scale (and then closes the
    // viewer). Pump the started ticker and then the 170 ms animation.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 60));

    await swipeLeft(tester);

    expect(changes, [1]);
  });
}
