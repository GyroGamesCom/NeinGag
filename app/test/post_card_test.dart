import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/media_player.dart';
import 'package:neingag/ui/post_card.dart';
import 'package:neingag/ui/post_card/feed_poster.dart';
import 'package:neingag/ui/post_detail_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The platform behind video_player, replaced to play without a device.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'fakes.dart';

class _FakeApi extends Api {
  _FakeApi(super.prefs);

  Completer<void>? pendingVote;

  @override
  Future<CommentPage> comments(Post post, {String? cursor}) async =>
      CommentPage(const [], null);

  @override
  Future<void> vote(
    String postId,
    int score, {
    String viewType = 'hot',
    String feedId = '',
  }) => (pendingVote = Completer<void>()).future;
}

class _FakeApp extends AppState {
  _FakeApp(this._settings, this._api);

  final SettingsStore _settings;
  final _FakeApi _api;
  final List<String> seen = [];
  final List<String> blocked = [];

  @override
  SettingsStore get settings => _settings;

  @override
  _FakeApi get api => _api;

  @override
  LocalDb get db => FakeLocalDb();

  @override
  Future<void> recordSeen(Post post) async => seen.add(post.id);

  @override
  Future<void> blockUser(Post post) async => blocked.add(post.id);
}

/// Every video loads at once and lasts ten seconds.
class _FakeVideoPlatform extends VideoPlayerPlatform {
  int _lastId = 0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async =>
      ++_lastId;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 10),
      size: const Size(640, 360),
    ),
  );

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(seconds: 1);

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

/// A photo that is wide enough for its whole card to fit the test screen.
Post _photo({String id = 'photo', int width = 700, int height = 300}) =>
    Post.fromJson({
      'id': id,
      'type': 'Photo',
      'title': 'Look at this',
      'upVoteCount': 5,
      'creator': {'accountId': 'a_1', 'loginName': 'alice'},
      'images': {
        'image700': {
          'url': 'https://example.com/$id.jpg',
          'width': width,
          'height': height,
        },
      },
    });

Post _video() => Post.fromJson({
  'id': 'video',
  'type': 'Animated',
  'title': 'Watch this',
  'images': {
    'image700': {
      'url': 'https://example.com/video.jpg',
      'width': 700,
      'height': 394,
    },
    'image460sv': {
      'url': 'https://example.com/video.mp4',
      'width': 460,
      'height': 258,
      'hasAudio': 1,
    },
  },
});

Future<_FakeApp> _pumpCard(
  WidgetTester tester,
  Post post, {
  Future<void> Function(Post post, int score)? onVote,
  VoidCallback? onBlocked,
  bool trackSeen = false,
  bool autoplayUnlocked = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsStore();
  await settings.load();
  final app = _FakeApp(settings, _FakeApi(prefs))
    ..videoAutoplayUnlocked = autoplayUnlocked;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PostCard(
              post: post,
              onVote: onVote,
              onBlocked: onBlocked,
              trackSeen: trackSeen,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return app;
}

/// Builds a pushed route and gets it past the first frame, which it spends
/// offstage while the heroes are measured. Far shorter than the time a double
/// tap would be waited for.
Future<void> _pumpRoute(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

/// Unmounts everything and lets the videos dispose their controllers.
Future<void> _tearDownTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 500));
}

/// A point on the picture that is clear of the buttons in its middle.
Offset _pictureCorner(WidgetTester tester, Finder media) =>
    tester.getTopLeft(media) + const Offset(20, 20);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    VideoPlayerPlatform.instance = _FakeVideoPlatform();
  });

  testWidgets('a single tap on the picture opens the viewer at once', (
    tester,
  ) async {
    await _pumpCard(tester, _photo());

    await tester.tapAt(_pictureCorner(tester, find.byType(FeedPoster)));
    await _pumpRoute(tester);

    final viewer = tester.widget<PostDetailPage>(find.byType(PostDetailPage));
    expect(viewer.initiallyExpanded, isTrue);
  });

  testWidgets('tapping the title opens the post like its picture', (
    tester,
  ) async {
    await _pumpCard(tester, _photo());

    await tester.tap(find.text('Look at this'));
    await _pumpRoute(tester);

    final viewer = tester.widget<PostDetailPage>(find.byType(PostDetailPage));
    expect(viewer.initiallyExpanded, isTrue);
    expect(viewer.initiallyComments, isFalse);
  });

  testWidgets('tapping the title of a post without media opens the comments', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      Post.fromJson({'id': 'text', 'type': 'Text', 'title': 'Just words'}),
    );

    await tester.tap(find.text('Just words'));
    await _pumpRoute(tester);

    final viewer = tester.widget<PostDetailPage>(find.byType(PostDetailPage));
    expect(viewer.initiallyComments, isTrue);
  });

  testWidgets('the picture gets its exact space before it has loaded', (
    tester,
  ) async {
    await _pumpCard(tester, _photo(height: 1400));

    final size = tester.getSize(find.byType(FeedPoster));
    expect(size.height, closeTo(size.width * 2, 0.5));
  });

  testWidgets('the play button plays in the feed without opening the viewer', (
    tester,
  ) async {
    await _pumpCard(tester, _video());
    final posterSize = tester.getSize(find.byType(FeedPoster));

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final player = find.byType(GagVideoPlayer);
    final state = tester.state<GagVideoPlayerState>(player);
    expect(find.byType(PostDetailPage), findsNothing);
    expect(state.isPlaying, isTrue);
    expect(tester.getSize(player), posterSize);

    // Pause from the controls and resume from the button over the picture.
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    expect(state.isPlaying, isFalse);
    await tester.tapAt(
      tester.getCenter(
        find.byWidgetPredicate(
          (widget) =>
              widget is Icon &&
              widget.icon == Icons.play_arrow &&
              widget.size == 44,
        ),
      ),
    );
    await tester.pump();
    expect(state.isPlaying, isTrue);
    expect(find.byType(PostDetailPage), findsNothing);

    // Anywhere else on the picture opens the viewer.
    await tester.tapAt(_pictureCorner(tester, player));
    await _pumpRoute(tester);
    expect(find.byType(PostDetailPage), findsOneWidget);

    await _tearDownTree(tester);
  });

  testWidgets('a video starts by itself only after it stayed in view', (
    tester,
  ) async {
    await _pumpCard(tester, _video(), autoplayUnlocked: true);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(GagVideoPlayer), findsNothing);

    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.byType(GagVideoPlayer), findsOneWidget);

    await _tearDownTree(tester);
  });

  testWidgets('a video does not start while another page covers the feed', (
    tester,
  ) async {
    final app = await _pumpCard(tester, _video());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    // Leaves the feed painted, like a viewer that is being swiped away.
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    app.unlockVideoAutoplay();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(GagVideoPlayer), findsNothing);

    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byType(GagVideoPlayer), findsOneWidget);

    await _tearDownTree(tester);
  });

  testWidgets('holding the picture opens the post menu', (tester) async {
    var reloads = 0;
    final app = await _pumpCard(tester, _photo(), onBlocked: () => reloads++);

    await tester.longPressAt(_pictureCorner(tester, find.byType(FeedPoster)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PostDetailPage), findsNothing);
    expect(find.text('Copy link'), findsOneWidget);

    // Blocking somebody asks first.
    await tester.tap(find.text('Block user'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Block @alice?'), findsOneWidget);
    expect(app.blocked, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Block'));
    await tester.pump();
    expect(app.blocked, ['photo']);
    expect(reloads, 1);
  });

  testWidgets('a failed vote is taken back', (tester) async {
    final post = _photo();
    final app = await _pumpCard(tester, post);

    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    expect(post.voteState, 1);
    expect(post.upVotes, 6);

    app.api.pendingVote!.completeError(StateError('offline'));
    await tester.pump();
    await tester.pump();
    expect(post.voteState, 0);
    expect(post.upVotes, 5);
    expect(find.textContaining('Vote failed'), findsOneWidget);
  });

  testWidgets('the action row responds above and below its slim buttons', (
    tester,
  ) async {
    final votes = <int>[];
    await _pumpCard(
      tester,
      _photo(),
      onVote: (_, score) async => votes.add(score),
    );
    final center = tester.getCenter(find.byIcon(Icons.arrow_upward_rounded));

    await tester.tapAt(center - const Offset(0, 25));
    await tester.pump();
    expect(votes, [1]);

    // A direct hit must not count twice.
    await tester.tapAt(center);
    await tester.pump();
    expect(votes, [1, 1]);
  });

  testWidgets('a post taller than the screen counts as seen once it stayed', (
    tester,
  ) async {
    final app = await _pumpCard(
      tester,
      _photo(id: 'tall', height: 3500),
      trackSeen: true,
    );
    expect(app.seen, isEmpty);

    await tester.pump(const Duration(milliseconds: 250));
    expect(app.seen, ['tall']);
  });
}
