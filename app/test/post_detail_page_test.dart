import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/fullscreen_media_page.dart';
import 'package:neingag/ui/page_routes.dart';
import 'package:neingag/ui/post_detail_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      await tester.dragFrom(center, const Offset(-140, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(next), findsOneWidget);
    }
  });

  testWidgets('double-tap on fullscreen media opens it zoomed in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final post = photo('a');

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs)),
        child: MaterialApp(
          home: PostDetailPage(post: post, initiallyExpanded: true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final center = tester.getCenter(find.byType(PostDetailPage));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(FullscreenMediaPage), findsOneWidget);
    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(
      controller.value.getMaxScaleOnAxis(),
      closeTo(FullscreenMediaPage.zoomedPhotoScale, 0.01),
    );
  });

  testWidgets('right swipe anywhere on comments returns to the feed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final comment = Comment.fromJson({
      'commentId': 'c1',
      'text': 'hello comment',
      'level': 1,
      'timestamp': 100,
      'user': {'loginName': 'alice', 'accountId': 'a_alice'},
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs, [comment])),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  PostDetailRoute<void>(
                    transition: PostDetailTransition.comments,
                    builder: (_) => PostDetailPage(
                      post: photo('a'),
                      initiallyComments: true,
                    ),
                  ),
                ),
                child: const Text('feed'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('feed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('hello comment'), findsOneWidget);

    // Start right on the left edge: the comments panel should still claim it
    // as a swipe back rather than ignoring the edge.
    final rect = tester.getRect(find.byType(PostDetailPage));
    await tester.dragFrom(
      Offset(rect.left + 4, rect.center.dy),
      const Offset(160, 0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final commentsOnlyHeaderTop = tester.getTopLeft(header).dy;
      expect(commentsOnlyHeaderTop, lessThan(80));
      expect(commentsOnlyHeaderTop, lessThan(splitHeaderTop));

      // Swiping down on the same bar brings the split view back.
      await tester.dragFrom(
        tester.getCenter(find.text('12')),
        const Offset(0, 140),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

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
