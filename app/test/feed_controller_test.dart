import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/post_fingerprinter.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/cached_feed.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/state/feed_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _FakeFingerprinter implements PostFingerprinter {
  _FakeFingerprinter(this.hashes);

  final Map<String, int> hashes;

  @override
  int? cached(Post post) => hashes[post.id];

  @override
  Future<int?> fingerprint(Post post) async => hashes[post.id];
}

class _FakeDb extends FakeLocalDb {
  Set<String> seen = {};
  Set<String> voted = {};
  Map<String, ({int hash, int seenAt})> fingerprints = {};
  List<Post> savedPosts = [];
  String? savedCursor;
  bool savedEnd = false;

  @override
  Future<Set<String>> seenIds() async => seen;

  @override
  Future<void> addSeen(Post post) async {
    seen.add(post.id);
  }

  @override
  Future<void> addSeenFingerprint(
    String postId,
    int hash, {
    int? seenAt,
  }) async {
    fingerprints[postId] = (
      hash: hash,
      seenAt: seenAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<Set<int>> seenFingerprints({int? since}) async => {
    for (final entry in fingerprints.values)
      if (since == null || entry.seenAt >= since) entry.hash,
  };

  @override
  Future<void> pruneSeenFingerprints({required int before}) async {
    fingerprints.removeWhere((_, entry) => entry.seenAt < before);
  }

  @override
  Future<Set<String>> blockedUsers() async => {};

  @override
  Future<Set<String>> votedPostIds() async => voted;

  @override
  Future<void> setPostVote(String postId, int vote) async {
    if (vote == 0) {
      voted.remove(postId);
    } else {
      voted.add(postId);
    }
  }

  @override
  Future<CachedFeed?> loadFeed(String key) async => null;

  @override
  Future<void> saveFeed(
    String key,
    List<Post> posts,
    String? after,
    bool didEnd,
  ) async {
    savedPosts = List.of(posts);
    savedCursor = after;
    savedEnd = didEnd;
  }

  @override
  Future<double> loadScroll(String key) async => 0;
}

class _FakeApi extends Api {
  _FakeApi(super.prefs);

  final List<(String, int)> votes = [];
  bool failNext = false;

  @override
  Future<void> vote(
    String postId,
    int score, {
    String viewType = 'hot',
    String feedId = '',
  }) async {
    if (failNext) {
      failNext = false;
      throw Exception('vote failed');
    }
    votes.add((postId, score));
  }
}

class _FakeApp extends AppState {
  _FakeApp(this._db, {this.fakeApi, PostFingerprinter? fingerprinter})
    : _fingerprinter = fingerprinter ?? _FakeFingerprinter({});

  final _FakeDb _db;
  final Api? fakeApi;
  final PostFingerprinter _fingerprinter;
  final SettingsStore _settings = SettingsStore();

  @override
  LocalDb get db => _db;

  @override
  SettingsStore get settings => _settings;

  @override
  PostFingerprinter get fingerprinter => _fingerprinter;

  @override
  Api get api => fakeApi!;

  @override
  bool get isLoggedIn => false;
}

Map<String, dynamic> _postJson(int n) => {
  'id': '$n',
  'title': 'Post $n',
  'url': 'https://9gag.com/gag/$n',
  'upVoteCount': n,
};

Map<String, dynamic> _page(int from, int to, String after, {int end = 0}) => {
  'posts': [for (var n = from; n <= to; n++) _postJson(n)],
  'after': after,
  'didEndOfList': end,
};

void main() {
  test(
    'loadMore skips pages filtered as seen instead of ending the feed',
    () async {
      final db = _FakeDb()..seen = {for (var n = 1; n <= 12; n++) '$n'};
      final app = _FakeApp(db);
      final pages = <String, Map<String, dynamic>>{
        '': _page(1, 2, '2'),
        '2': _page(3, 4, '4'),
        '4': _page(5, 6, '6'),
        '6': _page(7, 8, '8'),
        '8': _page(9, 10, '10'),
        '10': _page(11, 12, '12'),
        '12': _page(13, 14, '14'),
      };
      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => pages[cursor ?? '']!,
      );

      await controller.init();
      expect(controller.posts, isEmpty);
      expect(controller.didEnd, isFalse);
      expect(controller.cursor, '8');

      await controller.loadMore();

      expect(controller.posts.map((p) => p.id), ['13', '14']);
      expect(controller.cursor, '14');
      expect(controller.didEnd, isFalse);
      expect(db.savedEnd, isFalse);
    },
  );

  test('jumpToTop takes effect even while a refresh is in flight', () async {
    final db = _FakeDb();
    final app = _FakeApp(db);
    final firstPage = Completer<Map<String, dynamic>>();
    var fetches = 0;
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) {
        fetches++;
        if (fetches == 1) return firstPage.future;
        return Future.value(_page(1, 2, '2'));
      },
    );

    final refreshing = controller.refresh(jumpToTop: true);
    expect(controller.jumpToTopToken, 1);
    expect(controller.loading, isTrue);

    // A second double tap while the request is still running cannot start
    // another refresh, but it must still scroll the feed to the top.
    var notified = 0;
    controller.addListener(() => notified++);
    unawaited(controller.refresh(jumpToTop: true));
    expect(controller.jumpToTopToken, 2);
    expect(notified, 1);

    // The second call did not start another fetch; the first one is still
    // waiting on the completer.
    await Future<void>.delayed(Duration.zero);
    expect(fetches, 1);

    firstPage.complete(_page(1, 2, '2'));
    await refreshing;
    expect(controller.loading, isFalse);
    expect(controller.posts.map((p) => p.id), ['1', '2']);
  });

  test('hides posts with blocked tags and drops them live', () async {
    SharedPreferences.setMockInitialValues({});
    final db = _FakeDb();
    final app = _FakeApp(db);
    final pages = <String, Map<String, dynamic>>{
      '': {
        'posts': [
          {
            ..._postJson(1),
            'tags': [
              {'key': 'funny'},
            ],
          },
          {
            ..._postJson(2),
            'tags': [
              {'key': 'politics'},
            ],
          },
        ],
        'after': '2',
        'didEndOfList': 1,
      },
    };
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => pages[cursor ?? '']!,
    );

    await controller.init();
    expect(controller.posts.map((p) => p.id), ['1', '2']);

    await app.blockTag('politics');
    expect(controller.posts.map((p) => p.id), ['1']);
  });

  test('blocked titles and interests remove posts already on screen', () async {
    SharedPreferences.setMockInitialValues({});
    final db = _FakeDb();
    final app = _FakeApp(db);
    final pages = <String, Map<String, dynamic>>{
      '': {
        'posts': [
          {
            'id': '1',
            'title': 'A huge spoiler inside',
            'url': 'https://9gag.com/gag/1',
            'interests': ['funny'],
          },
          {
            'id': '2',
            'title': 'Normal post',
            'url': 'https://9gag.com/gag/2',
            'interests': ['politics'],
          },
          {
            'id': '3',
            'title': 'Another normal post',
            'url': 'https://9gag.com/gag/3',
            'interests': ['funny'],
          },
        ],
        'after': '3',
        'didEndOfList': 1,
      },
    };
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => pages[cursor ?? '']!,
    );

    await controller.init();
    expect(controller.posts.map((p) => p.id), ['1', '2', '3']);

    await app.blockTitle('spoiler');
    expect(controller.posts.map((p) => p.id), ['2', '3']);

    await app.blockInterest('politics');
    expect(controller.posts.map((p) => p.id), ['3']);
  });

  test('a real end of list still stops loadMore', () async {
    final db = _FakeDb();
    final app = _FakeApp(db);
    final pages = <String, Map<String, dynamic>>{
      '': _page(1, 2, '2'),
      '2': _page(3, 4, '4'),
      '4': _page(5, 6, '6'),
      '6': _page(7, 8, '8'),
      '8': _page(9, 10, '10', end: 1),
    };
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => pages[cursor ?? '']!,
    );

    await controller.init();
    await controller.loadMore();

    expect(controller.didEnd, isTrue);
    expect(db.savedEnd, isTrue);
  });

  test('removePost drops the post and caches the shortened feed', () async {
    final db = _FakeDb();
    final app = _FakeApp(db);
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => _page(1, 3, '3', end: 1),
    );

    await controller.init();
    expect(controller.posts.map((p) => p.id), ['1', '2', '3']);

    controller.removePost('2');

    expect(controller.posts.map((p) => p.id), ['1', '3']);
    expect(db.savedPosts.map((p) => p.id), ['1', '3']);
  });

  test('main feed hides locally voted and server-voted posts', () async {
    final db = _FakeDb()..voted = {'2'};
    final app = _FakeApp(db);
    final page = {
      'posts': [
        _postJson(1),
        _postJson(2),
        {..._postJson(3), 'isVoted': 1},
        {..._postJson(4), 'isVoted': -1},
      ],
      'after': '4',
      'didEndOfList': 1,
    };
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => page,
    );

    await controller.init();

    expect(controller.posts.map((p) => p.id), ['1']);
  });

  test('tag feeds keep showing voted posts', () async {
    final db = _FakeDb()..voted = {'2'};
    final app = _FakeApp(db);
    final page = {
      'posts': [
        _postJson(1),
        _postJson(2),
        {..._postJson(3), 'isVoted': 1},
        {..._postJson(4), 'isVoted': -1},
      ],
      'after': '4',
      'didEndOfList': 1,
    };
    final controller = FeedController(
      app: app,
      key: 'tag:test',
      filterSeen: false,
      filterVoted: false,
      fetcher: ({cursor, required count}) async => page,
    );

    await controller.init();

    expect(controller.posts.map((p) => p.id), ['1', '2', '3', '4']);
  });

  test('voting removes the post and persists the vote', () async {
    SharedPreferences.setMockInitialValues({});
    final db = _FakeDb();
    final api = _FakeApi(await SharedPreferences.getInstance());
    final app = _FakeApp(db, fakeApi: api);
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => _page(1, 3, '3', end: 1),
    );

    await controller.init();
    await controller.vote(controller.posts[1], 1);

    expect(controller.posts.map((p) => p.id), ['1', '3']);
    expect(db.voted, {'2'});
    expect(db.savedPosts.map((p) => p.id), ['1', '3']);
    expect(api.votes, [('2', 1)]);

    await controller.vote(controller.posts[0], -1);

    expect(controller.posts.map((p) => p.id), ['3']);
    expect(db.voted, {'1', '2'});
    expect(api.votes, [('2', 1), ('1', -1)]);
  });

  test('a failed vote keeps the post and does not remember the vote', () async {
    SharedPreferences.setMockInitialValues({});
    final db = _FakeDb();
    final api = _FakeApi(await SharedPreferences.getInstance())
      ..failNext = true;
    final app = _FakeApp(db, fakeApi: api);
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => _page(1, 3, '3', end: 1),
    );

    await controller.init();
    final post = controller.posts[1];
    await expectLater(controller.vote(post, 1), throwsException);

    expect(controller.posts.map((p) => p.id), ['1', '2', '3']);
    expect(post.voteState, 0);
    expect(post.upVotes, 2);
    expect(db.voted, isEmpty);
  });

  test('a vote recorded outside the feed removes the post live', () async {
    final db = _FakeDb();
    final app = _FakeApp(db);
    final controller = FeedController(
      app: app,
      key: 'test:feed',
      fetcher: ({cursor, required count}) async => _page(1, 3, '3', end: 1),
    );

    await controller.init();
    await app.recordPostVote('2', 1);
    await Future<void>.delayed(Duration.zero);

    expect(controller.posts.map((p) => p.id), ['1', '3']);
    expect(db.savedPosts.map((p) => p.id), ['1', '3']);
  });

  group('repost filtering', () {
    const baseHash = 0x0F03E1AB0B4BCB8B;
    const similarHash = baseHash ^ 0x3FF; // 10 bits apart, still a repost
    const farHash = baseHash ^ 0xFFFF; // unrelated image

    test('hides posts whose thumbnail matches a seen fingerprint', () async {
      SharedPreferences.setMockInitialValues({});
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({
        '1': baseHash,
        '2': similarHash,
        '3': farHash,
      });
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      await app.recordSeen(Post.fromJson(_postJson(1)));

      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2), _postJson(3)],
          'after': '3',
          'didEndOfList': 1,
        },
      );

      await controller.init();

      expect(controller.posts.map((p) => p.id), ['3']);
    });

    test('can be turned off in settings', () async {
      SharedPreferences.setMockInitialValues({'setting_hide_reposts': false});
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({
        '1': baseHash,
        '2': similarHash,
      });
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      await app.settings.load();
      await app.recordSeen(Post.fromJson(_postJson(1)));

      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2)],
          'after': '2',
          'didEndOfList': 1,
        },
      );

      await controller.init();

      expect(controller.posts.map((p) => p.id), ['2']);
    });

    test('show seen posts still shows reposts', () async {
      SharedPreferences.setMockInitialValues({'setting_show_seen': true});
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({
        '1': baseHash,
        '2': similarHash,
      });
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      await app.settings.load();
      await app.recordSeen(Post.fromJson(_postJson(1)));

      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2)],
          'after': '2',
          'didEndOfList': 1,
        },
      );

      await controller.init();

      expect(controller.posts.map((p) => p.id), ['2']);
    });

    test('tag feeds keep showing reposts', () async {
      SharedPreferences.setMockInitialValues({});
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({
        '1': baseHash,
        '2': similarHash,
      });
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      await app.recordSeen(Post.fromJson(_postJson(1)));

      final controller = FeedController(
        app: app,
        key: 'tag:test',
        filterSeen: false,
        filterVoted: false,
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2)],
          'after': '2',
          'didEndOfList': 1,
        },
      );

      await controller.init();

      expect(controller.posts.map((p) => p.id), ['2']);
    });

    test('drops a same-feed repost once its original is seen', () async {
      SharedPreferences.setMockInitialValues({});
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({
        '1': baseHash,
        '2': baseHash,
        '3': farHash,
      });
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => _page(1, 3, '3', end: 1),
      );

      await controller.init();
      expect(controller.posts.map((p) => p.id), ['1', '2', '3']);

      await app.recordSeen(controller.posts[0]);
      await pumpEventQueue();

      expect(controller.posts.map((p) => p.id), ['1', '3']);
      expect(db.fingerprints.keys, ['1']);
      expect(db.savedPosts.map((p) => p.id), ['1', '3']);
    });

    test('retention ignores and prunes expired fingerprints', () async {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime.now().millisecondsSinceEpoch;
      final db = _FakeDb()
        ..fingerprints['old'] = (
          hash: baseHash,
          seenAt: now - const Duration(days: 100).inMilliseconds,
        );
      final fingerprinter = _FakeFingerprinter({'2': baseHash});
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2)],
          'after': '2',
          'didEndOfList': 1,
        },
      );

      await controller.init();

      expect(controller.posts.map((p) => p.id), ['2']);
      expect(db.fingerprints, isEmpty);
    });

    test('a longer retention keeps older fingerprints active', () async {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime.now().millisecondsSinceEpoch;
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({'1': baseHash, '2': baseHash});
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      await app.settings.setRepostRetention(RepostRetention.year1);
      await app.recordSeen(Post.fromJson(_postJson(1)));
      // Age the stored fingerprint by 200 days, still inside a year.
      final stored = db.fingerprints['1']!;
      db.fingerprints['1'] = (
        hash: stored.hash,
        seenAt: now - const Duration(days: 200).inMilliseconds,
      );

      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2)],
          'after': '2',
          'didEndOfList': 1,
        },
      );

      await controller.init();

      expect(controller.posts, isEmpty);
      expect(db.fingerprints.keys, ['1']);
    });

    test('turning hide reposts on drops reposts already on screen', () async {
      SharedPreferences.setMockInitialValues({'setting_hide_reposts': false});
      final db = _FakeDb();
      final fingerprinter = _FakeFingerprinter({'1': baseHash, '2': baseHash});
      final app = _FakeApp(db, fingerprinter: fingerprinter);
      await app.settings.load();
      await app.recordSeen(Post.fromJson(_postJson(1)));
      final controller = FeedController(
        app: app,
        key: 'test:feed',
        fetcher: ({cursor, required count}) async => {
          'posts': [_postJson(2)],
          'after': '2',
          'didEndOfList': 1,
        },
      );
      await controller.init();
      expect(controller.posts.map((p) => p.id), ['2']);

      await app.setHideReposts(true);
      await pumpEventQueue();

      expect(controller.posts, isEmpty);
      expect(db.savedPosts, isEmpty);
    });

    test('shortening retention prunes old fingerprints', () async {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime.now().millisecondsSinceEpoch;
      final db = _FakeDb();
      final app = _FakeApp(db);
      await app.settings.setRepostRetention(RepostRetention.year1);
      db.fingerprints['old'] = (
        hash: baseHash,
        seenAt: now - const Duration(days: 200).inMilliseconds,
      );

      await app.setRepostRetention(RepostRetention.months6);

      expect(db.fingerprints, isEmpty);
    });
  });
}
