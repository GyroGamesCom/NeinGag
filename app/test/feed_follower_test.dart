import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/cached_feed.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/state/feed_controller.dart';
import 'package:neingag/ui/feed_page.dart';
import 'package:neingag/ui/media_player.dart';
import 'package:neingag/ui/post_card.dart';
import 'package:neingag/ui/post_detail_page.dart';
import 'package:neingag/ui/recents_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_video_platform.dart';
import 'fakes.dart';

class _FakeApi extends Api {
  _FakeApi(super.prefs);

  @override
  Future<CommentPage> comments(Post post, {String? cursor}) async =>
      CommentPage(const [], null);
}

class _FakeDb extends FakeLocalDb {
  _FakeDb(this.posts);

  final List<Post> posts;

  @override
  Future<CachedFeed?> loadFeed(String key) async => CachedFeed(
    posts: posts,
    after: null,
    didEnd: true,
    updatedAt: DateTime.now().millisecondsSinceEpoch,
  );

  @override
  Future<List<Post>> recents({int limit = 60}) async => [...posts];
}

class _FakeApp extends AppState {
  _FakeApp(this._settings, this._api, this._db);

  final SettingsStore _settings;
  final Api _api;
  final LocalDb _db;
  final Set<String> seen = {};

  @override
  SettingsStore get settings => _settings;

  @override
  Api get api => _api;

  @override
  LocalDb get db => _db;

  @override
  Future<void> recordSeen(Post post) async => seen.add(post.id);
}

Post _post(String id, [Map<String, Object> media = const {}]) =>
    Post.fromJson({'id': id, 'type': 'Text', 'title': 'post $id', ...media});

Post _photo(String id, {int height = 700}) => _post(id, {
  'type': 'Photo',
  'images': {
    'image700': {
      'url': 'https://example.com/$id.jpg',
      'width': 700,
      'height': height,
    },
  },
});

Post _video(String id) => _post(id, {
  'type': 'Animated',
  'images': {
    'image700': {
      'url': 'https://example.com/$id.jpg',
      'width': 700,
      'height': 394,
    },
    'image460sv': {
      'url': 'https://example.com/$id.mp4',
      'width': 460,
      'height': 258,
    },
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(FakeVideoPlatform.install);

  /// The floating bar above the first post, the same height as an [AppBar].
  const topBar = kToolbarHeight;

  /// Enough frames for a gesture to settle and for the feed to catch up. The
  /// loading spinners never stop, so `pumpAndSettle` would not return.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<_FakeApp> pumpPage(
    WidgetTester tester,
    List<Post> posts,
    Widget Function(_FakeApp app) page,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'setting_swipe_next_post': true});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final app = _FakeApp(settings, _FakeApi(prefs), _FakeDb(posts));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(home: page(app)),
      ),
    );
    await settle(tester);
    return app;
  }

  late FeedController controller;

  Future<_FakeApp> pumpFeed(WidgetTester tester, List<Post> posts) =>
      pumpPage(tester, posts, (app) {
        controller = FeedController(
          app: app,
          key: 'test:feed',
          fetcher: ({cursor, required count}) => throw UnimplementedError(),
        );
        return Scaffold(
          body: FeedPage(
            controller: controller,
            title: 'Home',
            topClearance: topBar,
          ),
        );
      });

  /// Unmounts everything and lets pending timers run out.
  Future<void> tearDownTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(WidgetTester tester, String id) async {
    await tester.tap(find.text('post $id'));
    await settle(tester);
    expect(find.byType(PostDetailPage), findsOneWidget);
    expect(find.byType(PostCard), findsNothing);
  }

  Future<void> swipeTo(WidgetTester tester, String id) async {
    await tester.dragFrom(const Offset(300, 400), const Offset(-125, 0));
    await settle(tester);
    expect(find.text('post $id'), findsOneWidget);
    // The viewer hides the feed again once it is in place.
    expect(find.byType(PostCard), findsNothing);
  }

  Finder cardOf(String id) => find.byWidgetPredicate(
    (widget) => widget is PostCard && widget.post.id == id,
  );

  /// Drags the media down until the feed shows through and returns the top of
  /// the card of post [id] there, then closes the viewer.
  Future<double> closeOver(WidgetTester tester, String id) async {
    final finger = await tester.startGesture(const Offset(200, 400));
    await finger.moveBy(const Offset(0, 20));
    await finger.moveBy(const Offset(0, 100));
    await tester.pump();
    final top = tester.getTopLeft(cardOf(id)).dy;
    await finger.moveBy(const Offset(0, 120));
    await finger.up();
    await settle(tester);
    expect(find.byType(PostDetailPage), findsNothing);
    expect(tester.getTopLeft(cardOf(id)).dy, closeTo(top, 0.5));
    return top;
  }

  testWidgets('the feed follows the viewer to the post it was swiped to', (
    tester,
  ) async {
    final app = await pumpFeed(tester, [
      for (final (index, id) in 'abcdefgh'.split('').indexed)
        _photo(id, height: 300 + 250 * (index % 4)),
    ]);

    await open(tester, 'a');
    for (final id in ['b', 'c', 'd']) {
      await swipeTo(tester, id);
    }

    expect(await closeOver(tester, 'd'), closeTo(topBar, 0.5));
    // Nobody will scroll past these in the feed any more.
    expect(app.seen, containsAll(['b', 'c', 'd']));

    // The next viewer starts from there.
    await open(tester, 'd');
    await swipeTo(tester, 'e');
    expect(await closeOver(tester, 'e'), closeTo(topBar, 0.5));

    await tearDownTree(tester);
    controller.dispose();
  });

  testWidgets('the feed stays where it is without a swipe', (tester) async {
    await pumpFeed(tester, [
      _photo('a', height: 300),
      _photo('b'),
      _photo('c'),
    ]);
    final top = tester.getTopLeft(cardOf('b')).dy;
    expect(top, greaterThan(topBar));

    await open(tester, 'b');
    expect(await closeOver(tester, 'b'), closeTo(top, 0.5));

    await tearDownTree(tester);
    controller.dispose();
  });

  testWidgets('the feed gets past a long run of posts without media', (
    tester,
  ) async {
    final app = await pumpFeed(tester, [
      _photo('a'),
      for (var n = 1; n <= 40; n++) _post('text$n'),
      _photo('b', height: 1400),
      _photo('c'),
    ]);

    await open(tester, 'a');
    await swipeTo(tester, 'b');

    expect(await closeOver(tester, 'b'), closeTo(topBar, 0.5));
    // Skipped, so they are still new.
    expect(app.seen, contains('b'));
    expect(app.seen, isNot(contains('text30')));

    await tearDownTree(tester);
    controller.dispose();
  });

  testWidgets('the last post stops at the end of the feed', (tester) async {
    await pumpFeed(tester, [
      _photo('a'),
      _photo('b'),
      _photo('c'),
      _photo('d', height: 200),
    ]);

    await open(tester, 'a');
    for (final id in ['b', 'c', 'd']) {
      await swipeTo(tester, id);
    }

    expect(await closeOver(tester, 'd'), greaterThan(topBar));
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    expect(tester.getBottomLeft(cardOf('d')).dy, lessThan(800));

    await tearDownTree(tester);
    controller.dispose();
  });

  testWidgets('a post the feed no longer has does not move it', (tester) async {
    await pumpFeed(tester, [for (final id in 'abcdefgh'.split('')) _photo(id)]);

    await open(tester, 'a');
    await swipeTo(tester, 'b');
    controller.removePost('c');
    await swipeTo(tester, 'c');
    expect(await closeOver(tester, 'b'), closeTo(topBar, 0.5));

    await tearDownTree(tester);
    controller.dispose();
  });

  testWidgets('other lists follow the viewer as well', (tester) async {
    await pumpPage(tester, [
      for (final id in 'abcdefgh'.split('')) _photo(id),
    ], (_) => const RecentsPage());

    await open(tester, 'a');
    for (final id in ['b', 'c', 'd']) {
      await swipeTo(tester, id);
    }
    expect(await closeOver(tester, 'd'), closeTo(topBar, 0.5));

    await tearDownTree(tester);
  });

  testWidgets('a video that was swiped to plays on in the feed', (
    tester,
  ) async {
    final app = await pumpFeed(tester, [
      _photo('a', height: 1400),
      _video('v'),
      _photo('b', height: 1400),
    ]);
    app.unlockVideoAutoplay();

    await open(tester, 'a');
    await swipeTo(tester, 'v');
    final player = find.byType(GagVideoPlayer);
    final live = tester.state<GagVideoPlayerState>(player).controller;
    expect(live, isNotNull);

    expect(await closeOver(tester, 'v'), closeTo(topBar, 0.5));
    final inline = tester.state<GagVideoPlayerState>(player);
    expect(inline.widget.feedMode, isTrue);
    expect(inline.controller, same(live));
    expect(inline.isPlaying, isTrue);

    await tearDownTree(tester);
    controller.dispose();
  });
}
