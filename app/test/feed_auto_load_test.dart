import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/post_fingerprinter.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/state/feed_controller.dart';
import 'package:neingag/ui/feed_page.dart';
import 'package:provider/provider.dart';

import 'fakes.dart';

class _FakeFingerprinter implements PostFingerprinter {
  @override
  int? cached(Post post) => null;

  @override
  Future<int?> fingerprint(Post post) async => null;
}

class _FakeDb extends FakeLocalDb {
  Set<String> seen = {};

  @override
  Future<Set<String>> seenIds() async => seen;

  @override
  Future<void> addSeen(Post post) async {
    seen.add(post.id);
  }
}

class _FakeApp extends AppState {
  _FakeApp(this._db);

  final _FakeDb _db;
  final SettingsStore _settings = SettingsStore();
  final PostFingerprinter _fingerprinter = _FakeFingerprinter();

  @override
  LocalDb get db => _db;

  @override
  SettingsStore get settings => _settings;

  @override
  PostFingerprinter get fingerprinter => _fingerprinter;

  @override
  Api get api => throw UnimplementedError();

  @override
  bool get isLoggedIn => false;

  @override
  Future<void> recordSeen(Post post) async {
    await _db.addSeen(post);
  }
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
  testWidgets(
    'feed keeps loading automatically while parked at the bottom when pages '
    'are filtered as seen',
    (tester) async {
      final db = _FakeDb()
        ..seen = {
          '1',
          '2',
          '3',
          '4',
          '7',
          '8',
          '9',
          '10',
          '11',
          '12',
          '13',
          '14',
        };
      final app = _FakeApp(db);
      final pages = <String, Map<String, dynamic>>{
        '': _page(1, 2, '2'),
        '2': _page(3, 4, '4'),
        '4': _page(5, 6, '6'),
        '6': _page(7, 8, '8'),
        '8': _page(9, 10, '10'),
        '10': _page(11, 12, '12'),
        '12': _page(13, 14, '14'),
        '14': _page(15, 16, '16'),
        '16': {
          'posts': <Map<String, dynamic>>[],
          'after': '16',
          'didEndOfList': 1,
        },
      };
      final controller = FeedController(
        app: app,
        key: 'test:feed',
        pageSize: 2,
        fetcher: ({cursor, required count}) async => pages[cursor ?? '']!,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: Scaffold(
              body: FeedPage(controller: controller, title: 'Home'),
            ),
          ),
        ),
      );

      // First refresh settles on posts 5 and 6; the next four pages are all
      // filtered as seen, so the controller returns without adding posts.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(controller.posts.map((p) => p.id), ['5', '6', '15', '16']);
      expect(controller.didEnd, isTrue);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      controller.dispose();
    },
  );
}
