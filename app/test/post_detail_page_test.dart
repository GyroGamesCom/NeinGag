import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/media_player.dart';
import 'package:neingag/ui/page_routes.dart';
import 'package:neingag/ui/post_detail_page.dart';
import 'package:neingag/ui/post_media_hero.dart';
import 'package:neingag/ui/viewer/zoomable_media.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_video_platform.dart';
import 'fakes.dart';

class _FakeApi extends Api {
  _FakeApi(super.prefs, [this._comments = const []]);

  final List<Comment> _comments;

  @override
  Future<CommentPage> comments(Post post, {String? cursor}) async =>
      CommentPage(_comments, null);
}

class _FakeAppState extends AppState {
  _FakeAppState(this._settings, this._api);

  final SettingsStore _settings;
  final Api _api;

  @override
  SettingsStore get settings => _settings;

  @override
  Api get api => _api;

  @override
  LocalDb get db => FakeLocalDb();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Post photo(String id, {String? title}) => Post.fromJson({
    'id': id,
    'type': 'Photo',
    'title': title ?? 'post $id',
    'images': {
      'image700': {'url': 'https://example.com/$id.jpg'},
    },
  });

  Comment comment(String text) => Comment.fromJson({
    'commentId': 'c1',
    'text': text,
    'level': 1,
    'timestamp': 100,
    'user': {'loginName': 'alice', 'accountId': 'a_alice'},
  });

  /// Lets a released gesture come to rest. The loading spinners in the viewer
  /// never stop, so `pumpAndSettle` would not return.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  /// Opens [viewer] on top of a feed on a 400x800 screen, the way a card does.
  Future<void> openViewer(
    WidgetTester tester,
    PostDetailPage viewer, {
    Map<String, Object> settings = const {},
    List<Comment> comments = const [],
    PostDetailTransition transition = PostDetailTransition.media,
    Widget? card,
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(settings);
    final prefs = await SharedPreferences.getInstance();
    final store = SettingsStore();
    await store.load();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(store, _FakeApi(prefs, comments)),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  PostDetailRoute<void>(
                    transition: transition,
                    builder: (_) => viewer,
                  ),
                ),
                child: Column(children: [const Text('feed'), ?card]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('feed'));
    await settle(tester);
    expect(find.byType(PostDetailPage), findsOneWidget);
    expect(find.text('feed'), findsNothing);
  }

  Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(position);
    await settle(tester);
  }

  double zoom(WidgetTester tester) =>
      tester.state<ZoomableMediaState>(find.byType(ZoomableMedia)).view.scale;

  double commentsTop(WidgetTester tester) =>
      tester.getTopLeft(find.text('Comments')).dy;

  testWidgets('a poll post shows its poll options in the viewer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final pollPost = Post.fromJson({
      'id': 'poll',
      'type': 'Photo',
      'title': '',
      'images': {
        'image700': {'url': 'https://example.com/poll.jpg'},
      },
      'polling': {
        'type': 'simple',
        'options': [
          {'type': 'text', 'display': '1'},
          {'type': 'text', 'display': '2'},
        ],
        'duration': 172800,
        'metrics': {
          'options': [
            {'type': 'text', 'display': '1'},
            {'type': 'text', 'display': '2'},
          ],
          'counts': [3, 1],
          'total_votes': 4,
          'user_voted_option': null,
          'is_active': false,
          'duration': 172800,
          'created_at': 100,
          'ends_at': 200,
        },
      },
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(post: pollPost, initiallyExpanded: false),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('4 votes'), findsOneWidget);
    expect(find.text('Ended in 2d'), findsOneWidget);
  });

  testWidgets('the post viewer swipes through several posts in a row', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'setting_swipe_next_post': true});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final posts = [photo('a'), photo('b'), photo('c'), photo('d')];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(
            post: posts.first,
            siblings: posts,
            initiallyExpanded: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('post a'), findsOneWidget);
    final center = tester.getCenter(find.byType(PostDetailPage));
    for (final next in ['post b', 'post c', 'post d']) {
      await tester.dragFrom(center, const Offset(-390, 0));
      await settle(tester);
      expect(find.text(next), findsOneWidget);
    }
  });

  testWidgets('swiping goes on past the posts that were loaded', (
    tester,
  ) async {
    final posts = [photo('a'), photo('b')];
    var pages = 0;
    await openViewer(
      tester,
      PostDetailPage(
        post: posts.first,
        siblings: [...posts],
        loadMoreSiblings: () async {
          if (++pages == 1) posts.addAll([photo('c'), photo('d')]);
          return posts;
        },
        initiallyExpanded: true,
      ),
      settings: {'setting_swipe_next_post': true},
    );

    for (final next in ['post b', 'post c', 'post d']) {
      await tester.dragFrom(const Offset(300, 400), const Offset(-125, 0));
      await settle(tester);
      expect(find.text(next), findsOneWidget);
    }
    // The end asks once more and stays where it is.
    final asked = pages;
    await tester.dragFrom(const Offset(300, 400), const Offset(-125, 0));
    await settle(tester);
    expect(pages, asked + 1);
    expect(find.text('post d'), findsOneWidget);
  });

  group('swiping left over the comments', () {
    const overComments = Offset(300, 600);

    Future<void> openPosts(WidgetTester tester, {bool comments = false}) =>
        openViewer(
          tester,
          PostDetailPage(
            post: photo('a'),
            siblings: [photo('a'), photo('b'), photo('c')],
            initiallyComments: comments,
          ),
          settings: {'setting_swipe_next_post': true},
          comments: [comment('first!')],
        );

    testWidgets('opens the next post in the split view', (tester) async {
      await openPosts(tester);
      final split = commentsTop(tester);

      for (final next in ['post b', 'post c']) {
        await tester.dragFrom(overComments, const Offset(-125, 0));
        await settle(tester);
        expect(find.text(next), findsOneWidget);
        expect(commentsTop(tester), closeTo(split, 0.5));
      }
    });

    testWidgets('springs back when it is too short', (tester) async {
      await openPosts(tester);

      await tester.dragFrom(overComments, const Offset(-110, 0));
      await settle(tester);

      expect(find.text('post a'), findsOneWidget);
    });

    testWidgets('does nothing when they fill the screen', (tester) async {
      await openPosts(tester, comments: true);

      await tester.dragFrom(overComments, const Offset(-200, 0));
      await settle(tester);

      expect(find.text('post a'), findsOneWidget);
    });

    testWidgets('does nothing while a comment is being written', (
      tester,
    ) async {
      await openPosts(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);

      await tester.dragFrom(const Offset(300, 420), const Offset(-200, 0));
      await settle(tester);

      expect(find.text('post a'), findsOneWidget);
    });
  });

  testWidgets('double-tap zooms the photo where it is', (tester) async {
    await openViewer(
      tester,
      PostDetailPage(post: photo('a'), initiallyExpanded: true),
    );
    const center = Offset(200, 400);
    expect(zoom(tester), 1);

    await doubleTapAt(tester, center);
    expect(zoom(tester), closeTo(2.5, 0.001));

    // One finger now moves the picture and nothing else.
    for (final drag in const [Offset(180, 0), Offset(0, 300)]) {
      await tester.dragFrom(center, drag);
      await settle(tester);
      expect(find.byType(PostDetailPage), findsOneWidget);
      expect(tester.getTopLeft(find.byType(PostDetailPage)), Offset.zero);
      expect(find.text('feed'), findsNothing);
    }

    await doubleTapAt(tester, center);
    expect(zoom(tester), 1);
    await tester.dragFrom(center, const Offset(190, 0));
    await settle(tester);
    expect(find.byType(PostDetailPage), findsNothing);
  });

  testWidgets('double-tap in the split view zooms in full screen', (
    tester,
  ) async {
    await openViewer(tester, PostDetailPage(post: photo('a')));
    expect(commentsTop(tester), inInclusiveRange(352, 400));

    await doubleTapAt(tester, const Offset(200, 200));

    expect(zoom(tester), closeTo(2.5, 0.001));
    expect(commentsTop(tester), greaterThan(799));
  });

  testWidgets('without double-tap zoom a tap shows the controls at once', (
    tester,
  ) async {
    await openViewer(
      tester,
      PostDetailPage(post: photo('a'), initiallyExpanded: true),
      settings: {'setting_double_tap_fullscreen': false},
    );
    double backButtonOpacity() => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byTooltip('Back'),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    expect(backButtonOpacity(), 0);

    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    expect(backButtonOpacity(), 1);

    await doubleTapAt(tester, const Offset(200, 400));
    expect(zoom(tester), 1);
  });

  testWidgets('dragging the photo down uncovers the feed and closes', (
    tester,
  ) async {
    await openViewer(
      tester,
      PostDetailPage(post: photo('a'), initiallyExpanded: true),
    );

    final finger = await tester.startGesture(const Offset(200, 400));
    await finger.moveBy(const Offset(0, 20));
    await finger.moveBy(const Offset(0, 100));
    await tester.pump();
    expect(find.text('feed'), findsOneWidget);
    expect(find.byType(PostDetailPage), findsOneWidget);

    // Less than a fifth of the screen: the photo goes back to its place.
    await finger.up();
    await settle(tester);
    expect(find.byType(PostDetailPage), findsOneWidget);
    expect(find.text('feed'), findsNothing);

    await tester.dragFrom(const Offset(200, 400), const Offset(0, 220));
    await settle(tester);
    expect(find.byType(PostDetailPage), findsNothing);
    expect(find.text('feed'), findsOneWidget);
  });

  for (final (name, heroTag) in [('flies', Object()), ('glides', null)]) {
    testWidgets('after a short right swipe the photo $name back to the feed', (
      tester,
    ) async {
      await openViewer(
        tester,
        PostDetailPage(
          post: photo('a'),
          initiallyExpanded: true,
          heroTag: heroTag,
        ),
        // The card the photo was opened from.
        card: heroTag == null
            ? null
            : PostMediaHero(
                tag: heroTag,
                post: photo('a'),
                child: const SizedBox(width: 300, height: 200),
              ),
      );
      final viewer = find.byType(PostDetailPage);
      final media = find.byType(ZoomableMedia);

      // Too short: the photo gives way, the page stays, and both come back.
      var finger = await tester.startGesture(const Offset(200, 400));
      await finger.moveBy(const Offset(20, 0));
      await finger.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(tester.getTopLeft(viewer), Offset.zero);
      expect(tester.getCenter(media).dx, greaterThan(220));
      expect(find.text('feed'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await finger.up();
      await settle(tester);
      expect(viewer, findsOneWidget);
      expect(tester.getCenter(media).dx, 200);
      expect(find.text('feed'), findsNothing);

      // A little further it leaves with the finger still down.
      finger = await tester.startGesture(const Offset(200, 400));
      await finger.moveBy(const Offset(20, 0));
      await finger.moveBy(const Offset(45, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(viewer, findsOneWidget);
      expect(find.text('feed'), findsOneWidget);
      expect(
        find.byType(PostMediaHeroShuttle),
        heroTag == null ? findsNothing : findsOneWidget,
      );
      if (heroTag == null) {
        expect(tester.getCenter(media).dx, greaterThan(260));
      }
      await settle(tester);
      expect(viewer, findsNothing);
      expect(find.byType(PostMediaHeroShuttle), findsNothing);

      await finger.up();
      await settle(tester);
      expect(find.text('feed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the split view still slides away with the finger', (
    tester,
  ) async {
    await openViewer(tester, PostDetailPage(post: photo('a')));

    final finger = await tester.startGesture(const Offset(100, 200));
    await finger.moveBy(const Offset(20, 0));
    await finger.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(
      tester.getTopLeft(find.byType(PostDetailPage)).dx,
      closeTo(30, 0.001),
    );

    await finger.moveBy(const Offset(15, 0));
    await settle(tester);
    await finger.up();
    await settle(tester);
    expect(find.byType(PostDetailPage), findsNothing);
  });

  for (final enabled in [false, true]) {
    testWidgets('gestures ${enabled ? 'tick' : 'stay silent'} with haptics '
        '${enabled ? 'on' : 'off'}', (tester) async {
      var ticks = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') ticks++;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await openViewer(
        tester,
        PostDetailPage(post: photo('a'), initiallyExpanded: true),
        settings: {if (enabled) 'setting_gesture_haptics': true},
      );
      ticks = 0;

      // To the comments and back over the split view, a cancelled throw, and a
      // swipe back.
      await tester.dragFrom(const Offset(200, 600), const Offset(0, -200));
      await settle(tester);
      expect(ticks, enabled ? 1 : 0);
      for (var stage = 2; stage <= 3; stage++) {
        await tester.dragFrom(
          tester.getCenter(find.text('Comments')),
          const Offset(0, 200),
        );
        await settle(tester);
        expect(ticks, enabled ? stage : 0);
      }
      final finger = await tester.startGesture(const Offset(200, 300));
      await finger.moveBy(const Offset(0, 20));
      await finger.moveBy(const Offset(0, 200));
      await finger.moveBy(const Offset(0, -190));
      await finger.up();
      await settle(tester);
      expect(ticks, enabled ? 4 : 0);
      await tester.dragFrom(const Offset(200, 400), const Offset(120, 0));
      await settle(tester);
      expect(ticks, enabled ? 5 : 0);
      expect(find.byType(PostDetailPage), findsNothing);
    });
  }

  testWidgets('dragging the photo up pulls the comments in', (tester) async {
    await openViewer(
      tester,
      PostDetailPage(post: photo('a'), initiallyExpanded: true),
      comments: [comment('hello comment')],
    );
    final hidden = commentsTop(tester);

    final finger = await tester.startGesture(const Offset(200, 600));
    await finger.moveBy(const Offset(0, -20));
    await finger.moveBy(const Offset(0, -160));
    await tester.pump();
    expect(commentsTop(tester), closeTo(hidden - 160, 0.5));

    await finger.up();
    await settle(tester);
    // Straight to the comments, without a stop at the split view.
    expect(commentsTop(tester), lessThan(80));

    await tester.dragFrom(
      tester.getCenter(find.text('Comments')),
      const Offset(0, 200),
    );
    await settle(tester);
    // The split view keeps 352 of the 800 pixels for the media.
    expect(commentsTop(tester), closeTo(hidden - 448, 0.5));
  });

  testWidgets('pulling a short comment list down brings the media back', (
    tester,
  ) async {
    await openViewer(
      tester,
      PostDetailPage(post: photo('a')),
      comments: [comment('hello comment')],
    );
    final split = commentsTop(tester);

    // One comment does not fill the list, so there is nothing to scroll.
    final finger = await tester.startGesture(
      tester.getCenter(find.text('hello comment')),
    );
    await finger.moveBy(const Offset(0, 20));
    await finger.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(commentsTop(tester), closeTo(split + 60, 0.5));

    // Going back up returns the panel first.
    await finger.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(commentsTop(tester), closeTo(split + 20, 0.5));
    await finger.up();
    await settle(tester);
    expect(commentsTop(tester), closeTo(split, 0.5));

    await tester.dragFrom(
      tester.getCenter(find.text('hello comment')),
      const Offset(0, 220),
    );
    await settle(tester);
    expect(commentsTop(tester), greaterThan(799));
  });

  for (final (name, comments) in [
    ('without comments', <Comment>[]),
    ('with a single comment', [comment('hello comment')]),
  ]) {
    testWidgets('full-screen comments $name can be pulled down', (
      tester,
    ) async {
      await openViewer(
        tester,
        PostDetailPage(post: photo('a'), initiallyComments: true),
        comments: comments,
        transition: PostDetailTransition.comments,
      );
      expect(commentsTop(tester), lessThan(80));

      await tester.dragFrom(const Offset(200, 400), const Offset(0, 200));
      await settle(tester);

      expect(commentsTop(tester), inInclusiveRange(352, 400));
    });
  }

  group('video', () {
    final video = Post.fromJson({
      'id': 'v',
      'type': 'Animated',
      'title': 'post v',
      'images': {
        'image700': {'url': 'https://example.com/v.jpg'},
        'image700sv': {'url': 'https://example.com/v.mp4'},
      },
    });

    setUp(FakeVideoPlatform.install);

    GagVideoPlayerState player(WidgetTester tester) =>
        tester.state<GagVideoPlayerState>(find.byType(GagVideoPlayer));

    Future<void> tearDownViewer(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('pauses behind the comments and carries on afterwards', (
      tester,
    ) async {
      await openViewer(tester, PostDetailPage(post: video));
      final state = player(tester);
      expect(state.isPlaying, isTrue);

      final header = find.text('Comments');
      await tester.dragFrom(tester.getCenter(header), const Offset(0, -200));
      await settle(tester);
      expect(commentsTop(tester), lessThan(80));
      expect(state.isPlaying, isFalse);

      await tester.dragFrom(tester.getCenter(header), const Offset(0, 200));
      await settle(tester);
      expect(player(tester), same(state));
      expect(state.isPlaying, isTrue);

      await tearDownViewer(tester);
    });

    double controlsOpacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byType(Slider),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;

    testWidgets('full screen shows the controls with the title on a tap', (
      tester,
    ) async {
      await openViewer(
        tester,
        PostDetailPage(post: video, initiallyExpanded: true),
      );
      final picture = tester.getRect(find.byType(ZoomableMedia));
      expect(picture, const Rect.fromLTWH(0, 0, 400, 800));
      expect(controlsOpacity(tester), 0);

      // Hidden controls do not react.
      await tester.tapAt(tester.getCenter(find.byTooltip('Pause')));
      await settle(tester);
      expect(player(tester).isPlaying, isTrue);
      expect(controlsOpacity(tester), 1);
      expect(tester.getRect(find.byType(ZoomableMedia)), picture);

      await tester.tap(find.byTooltip('Pause'));
      await settle(tester);
      expect(player(tester).isPlaying, isFalse);
      expect(controlsOpacity(tester), 1);

      await tester.tapAt(const Offset(200, 200));
      await settle(tester);
      expect(controlsOpacity(tester), 0);

      await tearDownViewer(tester);
    });

    testWidgets('the split view keeps the controls below the picture', (
      tester,
    ) async {
      await openViewer(tester, PostDetailPage(post: video));

      expect(controlsOpacity(tester), 1);
      expect(
        tester.getRect(find.byType(ZoomableMedia)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(Slider)).top),
      );

      await tearDownViewer(tester);
    });

    testWidgets('a double-tap pauses and resumes', (tester) async {
      await openViewer(
        tester,
        PostDetailPage(post: video, initiallyExpanded: true),
      );

      // The second one lands on the play button of the paused video.
      for (final playing in [false, true, false]) {
        await doubleTapAt(tester, const Offset(200, 400));
        expect(player(tester).isPlaying, playing);
        expect(controlsOpacity(tester), 0);
        expect(zoom(tester), 1);
      }

      await tearDownViewer(tester);
    });

    testWidgets('a pinch zooms without the controls', (tester) async {
      await openViewer(
        tester,
        PostDetailPage(post: video, initiallyExpanded: true),
      );
      final seekBar = tester.getRect(find.byType(Slider));

      final left = await tester.startGesture(const Offset(150, 400));
      final right = await tester.startGesture(const Offset(250, 400));
      await left.moveBy(const Offset(-70, 0));
      await right.moveBy(const Offset(70, 0));
      await right.up();
      await left.up();
      await settle(tester);

      expect(zoom(tester), greaterThan(2));
      expect(tester.getRect(find.byType(Slider)), seekBar);
      expect(player(tester).isPlaying, isTrue);

      await tearDownViewer(tester);
    });

    testWidgets('dragging the seek bar does not swipe the page away', (
      tester,
    ) async {
      await openViewer(
        tester,
        PostDetailPage(post: video, initiallyExpanded: true),
      );

      await tester.tapAt(const Offset(200, 200));
      await settle(tester);

      final finger = await tester.startGesture(
        tester.getRect(find.byType(Slider)).centerLeft + const Offset(30, 0),
      );
      await finger.moveBy(const Offset(20, 0));
      await finger.moveBy(const Offset(250, 0));
      await tester.pump();
      expect(tester.getTopLeft(find.byType(PostDetailPage)), Offset.zero);
      await finger.up();
      await settle(tester);
      expect(find.byType(PostDetailPage), findsOneWidget);

      await tearDownViewer(tester);
    });
  });

  testWidgets('right swipe anywhere on comments returns to the feed', (
    tester,
  ) async {
    await openViewer(
      tester,
      PostDetailPage(post: photo('a'), initiallyComments: true),
      comments: [comment('hello comment')],
      transition: PostDetailTransition.comments,
    );
    expect(find.text('hello comment'), findsOneWidget);

    // Start right on the left edge: the comments panel should still claim it
    // as a swipe back rather than ignoring the edge.
    await tester.dragFrom(const Offset(4, 400), const Offset(65, 0));
    await settle(tester);

    expect(find.byType(PostDetailPage), findsNothing);
    expect(find.text('feed'), findsOneWidget);
  });

  testWidgets(
    'swipe up on the comments header expands comments to full screen',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = SettingsStore();
      await settings.load();
      final post = Post.fromJson({
        'id': 'a',
        'type': 'Photo',
        'title': 'post a',
        'commentsCount': 12,
        'tags': [
          {'key': 'funny'},
          {'key': 'cats'},
        ],
        'images': {
          'image700': {'url': 'https://example.com/a.jpg'},
        },
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: _FakeAppState(settings, _FakeApi(prefs)),
          child: MaterialApp(home: PostDetailPage(post: post)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final header = find.text('Comments');
      expect(header, findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('#funny #cats'), findsOneWidget);
      final splitHeaderTop = tester.getTopLeft(header).dy;
      expect(splitHeaderTop, greaterThan(150));

      // Start on the Comments count/hashtag bar, not the media above it.
      await tester.dragFrom(
        tester.getCenter(find.text('12')),
        const Offset(0, -140),
      );
      await settle(tester);

      final commentsOnlyHeaderTop = tester.getTopLeft(header).dy;
      expect(commentsOnlyHeaderTop, lessThan(80));
      expect(commentsOnlyHeaderTop, lessThan(splitHeaderTop));

      // Swiping down on the same bar brings the split view back.
      await tester.dragFrom(
        tester.getCenter(find.text('12')),
        const Offset(0, 140),
      );
      await settle(tester);

      expect(tester.getTopLeft(header).dy, greaterThan(150));
    },
  );

  testWidgets('fullscreen media title wraps instead of truncating', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'setting_fullscreen_overlay': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    const title =
        'A very long post title that should wrap across several lines above '
        'the fullscreen media so every word stays readable instead of being '
        'cut off with an ellipsis';
    final post = photo('a', title: title);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(post: post, initiallyExpanded: true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final text = tester.widget<Text>(find.text(title));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.getSize(find.text(title)).height, greaterThan(30));
    expect(tester.takeException(), isNull);
  });
}
