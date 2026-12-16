import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/api/api_exception.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/poll_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _FakeApi extends Api {
  _FakeApi(super.prefs);

  int voteCalls = 0;
  (String, int)? lastVote;
  bool failVote = false;
  PostPoll? results;
  PostPoll? voteResult;

  @override
  Future<PostPoll?> pollResults(String postId) async => results;

  @override
  Future<PostPoll?> votePoll(String postId, int optionIndex) async {
    voteCalls++;
    lastVote = (postId, optionIndex);
    if (failVote) throw ApiException('vote failed');
    return voteResult;
  }
}

class _FakeAppState extends AppState {
  _FakeAppState(this._settings, this._api, {this.loggedIn = true});

  final SettingsStore _settings;
  final _FakeApi _api;
  final bool loggedIn;

  @override
  SettingsStore get settings => _settings;

  @override
  Api get api => _api;

  @override
  LocalDb get db => FakeLocalDb();

  @override
  bool get isLoggedIn => loggedIn;
}

Post _pollPost({
  required int nowSeconds,
  int? endsAt,
  bool isActive = true,
  int? userVoted,
  List<int> counts = const [1, 2],
}) {
  final total = counts.fold<int>(0, (sum, value) => sum + value);
  final createdAt = (endsAt ?? nowSeconds) - 172800;
  return Post.fromJson({
    'id': 'poll1',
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
        'counts': counts,
        'total_votes': total,
        'user_voted_option': userVoted,
        'is_active': isActive,
        'duration': 172800,
        'created_at': createdAt,
        'ends_at': endsAt ?? (nowSeconds + 3600),
      },
    },
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<_FakeApi> pumpPoll(
    WidgetTester tester,
    Post post, {
    bool loggedIn = true,
    PostPoll? results,
    PostPoll? voteResult,
    bool failVote = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();
    final api = _FakeApi(prefs)
      ..results = results
      ..voteResult = voteResult
      ..failVote = failVote;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, api, loggedIn: loggedIn),
        child: MaterialApp(
          home: Scaffold(body: PollView(post: post)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return api;
  }

  testWidgets('active poll hides results until the user votes', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final post = _pollPost(nowSeconds: now);
    final api = await pumpPoll(tester, post);

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3 votes'), findsOneWidget);
    expect(find.textContaining('Ends in'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);

    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();

    expect(api.voteCalls, 1);
    expect(api.lastVote, ('poll1', 1));
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('4 votes'), findsOneWidget);

    // A second tap after voting must not vote again.
    await tester.tap(find.text('2'));
    await tester.pump();
    expect(api.voteCalls, 1);
  });

  testWidgets('uses the poll result returned by the vote endpoint', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final post = _pollPost(nowSeconds: now);
    final serverPoll = PostPoll.fromJson({
      'entry_id': 'poll1',
      'options': [
        {'index': 0, 'text': '1', 'votes': 10, 'percentage': 20.0},
        {'index': 1, 'text': '2', 'votes': 40, 'percentage': 80.0},
      ],
      'total_votes': 50,
      'user_voted_option': 1,
      'duration': 172800,
      'created_at': now - 10,
      'ends_at': now + 3600,
    });
    await pumpPoll(tester, post, voteResult: serverPoll);

    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();

    expect(find.text('20%'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('50 votes'), findsOneWidget);
  });

  testWidgets('rolls back an optimistic vote when the request fails', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final post = _pollPost(nowSeconds: now);
    final api = await pumpPoll(tester, post, failVote: true);

    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();

    expect(api.voteCalls, 1);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('3 votes'), findsOneWidget);
    expect(find.textContaining('Could not vote'), findsOneWidget);
  });

  testWidgets('ended poll shows results and ignores taps', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final post = _pollPost(
      nowSeconds: now,
      endsAt: now - 3600,
      isActive: false,
      counts: const [3, 1],
    );
    final api = await pumpPoll(tester, post);

    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('4 votes'), findsOneWidget);
    expect(find.text('Ended in 2d'), findsOneWidget);

    await tester.tap(find.text('1'));
    await tester.pump();
    expect(api.voteCalls, 0);
  });

  testWidgets('guests are prompted to log in instead of voting', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final post = _pollPost(nowSeconds: now);
    final api = await pumpPoll(tester, post, loggedIn: false);

    await tester.tap(find.text('1'));
    await tester.pump();

    expect(api.voteCalls, 0);
    expect(find.text('Log in to vote on polls'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('fetches fresh results for an active poll on mount', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final post = _pollPost(nowSeconds: now);
    final fresh = PostPoll.fromJson({
      'entry_id': 'poll1',
      'options': [
        {'index': 0, 'text': '1', 'votes': 5, 'percentage': 25.0},
        {'index': 1, 'text': '2', 'votes': 15, 'percentage': 75.0},
      ],
      'total_votes': 20,
      'user_voted_option': 0,
      'duration': 172800,
      'created_at': now,
      'ends_at': now + 3600,
    });
    await pumpPoll(tester, post, results: fresh);

    expect(find.text('20 votes'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
  });

  test('formats poll vote counts and status like 9GAG', () {
    expect(formatPollVoteCount(0), 'No votes');
    expect(formatPollVoteCount(1), '1 vote');
    expect(formatPollVoteCount(593), '593 votes');
    expect(formatPollVoteCount(1200), '1.2K votes');
    expect(formatPollVoteCount(2000), '2K votes');
    expect(formatPollVoteCount(3400000), '3.4M votes');

    final nowMs = DateTime(2026, 12, 15, 12).millisecondsSinceEpoch;
    final now = nowMs ~/ 1000;
    final active = PostPoll.fromJson({
      'type': 'simple',
      'options': [
        {'display': '1', 'votes': 1},
        {'display': '2', 'votes': 1},
      ],
      'metrics': {
        'counts': [1, 1],
        'total_votes': 2,
        'is_active': true,
        'created_at': now,
        'ends_at': now + 2 * 3600 + 14 * 60,
      },
    });
    expect(
      formatPollStatus(active, DateTime.fromMillisecondsSinceEpoch(nowMs)),
      'Ends in 2h 14m',
    );
    final ended = PostPoll.fromJson({
      'type': 'simple',
      'options': [
        {'display': '1', 'votes': 1},
        {'display': '2', 'votes': 1},
      ],
      'metrics': {
        'counts': [1, 1],
        'total_votes': 2,
        'is_active': false,
        'duration': 172800,
        'created_at': now - 172800,
        'ends_at': now - 1,
      },
    });
    expect(
      formatPollStatus(ended, DateTime.fromMillisecondsSinceEpoch(nowMs)),
      'Ended in 2d',
    );
  });
}
