import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/comments/comment_highlight.dart';
import 'package:neingag/ui/comments/comment_thread.dart';
import 'package:neingag/ui/comments_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class FakeCommentsApi extends Api {
  FakeCommentsApi(
    super.prefs, {
    required this.firstPage,
    this.anchored = const {},
    this.nextPage,
    this.replyPage = const CommentPage(<Comment>[], null),
    this.posted,
  });

  final CommentPage firstPage;

  /// The page returned for the cursor of [firstPage], or an error when null.
  CommentPage? nextPage;
  final Map<String, List<Comment>> anchored;
  final CommentPage replyPage;
  final Comment? posted;

  int nextPageCalls = 0;
  int replyCalls = 0;

  @override
  bool get isLoggedIn => posted != null;

  @override
  Future<CommentPage> comments(Post post, {String? cursor}) async {
    if (cursor == null) return firstPage;
    nextPageCalls++;
    return nextPage ?? (throw Exception('offline'));
  }

  @override
  Future<CommentPage> replies(Comment parent, {String? cursor}) async {
    replyCalls++;
    return replyPage;
  }

  @override
  Future<CommentPage> anchoredComments(
    Post post,
    String commentId, {
    required int level,
    int count = 50,
  }) async => CommentPage(anchored[commentId] ?? const [], null);

  @override
  Future<Comment?> addComment(
    Post post,
    String text, {
    String parent = '',
    bool follow = true,
    CommentMediaUpload? media,
  }) async => posted;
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

Comment comment(
  String id,
  String author,
  int timestamp, {
  required String text,
  int level = 2,
  String parent = '',
}) {
  return Comment.fromJson({
    'commentId': id,
    'parent': parent,
    'text': text,
    'level': level,
    'timestamp': timestamp,
    'user': {'loginName': author, 'accountId': 'a_$author'},
  });
}

/// A top-level comment with [replies] loaded.
Comment thread(String id, List<Comment> replies) {
  final root = comment(id, 'author_$id', 100, text: 'root $id', level: 1)
    ..childrenTotal = replies.length
    ..repliesLoaded = true;
  root.replies.addAll(replies);
  return root;
}

/// Plain replies that all answer the top-level comment.
List<Comment> siblings(int count) => [
  for (var i = 1; i <= count; i++)
    comment('r$i', 'user$i', 100 + i, text: 'reply $i', parent: 'a'),
];

/// Replies that each answer the one before. 9GAG only says so in the text;
/// [Comment.parent] always names the top-level comment.
List<Comment> chain(int count, {String parent = 'a'}) => [
  for (var i = 1; i <= count; i++)
    comment(
      'd$i',
      'u$i',
      100 + i,
      text: i == 1 ? 'level 1' : '@u${i - 1} level $i',
      parent: parent,
    ),
];

/// Short top-level comments that give the list something to scroll to.
List<Comment> others(int count, {String prefix = 'o'}) => [
  for (var i = 1; i <= count; i++) thread('$prefix$i', const []),
];

Post post() => Post.fromJson({
  'id': 'p1',
  'type': 'Photo',
  'title': 'post',
  'images': {
    'image700': {'url': 'https://example.com/p.jpg'},
  },
});

/// Shows [comments] on a phone-sized screen, starting at its very top.
Future<FakeCommentsApi> pumpComments(
  WidgetTester tester,
  List<Comment> comments, {
  String? next,
  CommentPage? nextPage,
  CommentPage replyPage = const CommentPage(<Comment>[], null),
  Map<String, List<Comment>> anchored = const {},
  Comment? posted,
  String? focusCommentId,
  bool nestSubReplies = true,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // A session without a login method would be recovered from a cached user.
  SharedPreferences.setMockInitialValues({
    if (posted != null) 'login_method': 1,
  });
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsStore();
  await settings.load();
  settings.nestSubReplies = nestSubReplies;

  final api = FakeCommentsApi(
    prefs,
    firstPage: CommentPage(comments, next),
    nextPage: nextPage,
    replyPage: replyPage,
    anchored: anchored,
    posted: posted,
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _FakeAppState(settings, api),
      child: MaterialApp(
        home: Scaffold(
          body: CommentsPage(
            post: post(),
            embedded: true,
            focusCommentId: focusCommentId,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Finder rowOf(Comment comment) => find.byKey(CommentRowKey(comment));

double topOf(WidgetTester tester, Comment comment) =>
    tester.getTopLeft(rowOf(comment)).dy;

double listHeight(WidgetTester tester) =>
    tester.getSize(find.byType(CustomScrollView)).height;

Future<void> scrollBy(WidgetTester tester, double distance) async {
  await tester.drag(find.byType(CustomScrollView), Offset(0, -distance));
  await tester.pumpAndSettle();
}

/// Opacity-independent check for a row that is tinted right now.
bool isTinted(WidgetTester tester, Comment comment) {
  final box = tester.widget<DecoratedBox>(
    find
        .descendant(of: rowOf(comment), matching: find.byType(DecoratedBox))
        .first,
  );
  return (box.decoration as BoxDecoration).color != null;
}

void main() {
  testWidgets('every loaded reply is part of one list', (tester) async {
    final root = thread('a', chain(8));
    await pumpComments(tester, [root]);

    for (final reply in root.replies) {
      expect(rowOf(reply), findsOneWidget);
    }
    expect(find.text('Continue this thread'), findsNothing);
    expect(find.byTooltip('Back to all comments'), findsNothing);
  });

  testWidgets('without nesting the replies stay a flat list', (tester) async {
    final root = thread('a', chain(4));
    await pumpComments(tester, [root], nestSubReplies: false);

    final first = tester.getTopLeft(find.text('level 1')).dx;
    expect(tester.getTopLeft(find.text('@u3 level 4')).dx, first);
  });

  testWidgets('collapsing from deep inside lands on the collapsed row', (
    tester,
  ) async {
    final root = thread('a', siblings(25));
    await pumpComments(tester, [root, ...others(15)]);
    expect(find.byTooltip('Collapse thread'), findsNothing);

    await scrollBy(tester, 900);
    expect(topOf(tester, root), lessThan(-500));

    await tester.tap(find.byTooltip('Collapse thread'));
    await tester.pump();

    // Right in the next frame, without passing through other content.
    expect(root.collapsed, isTrue);
    expect(find.text('+25'), findsOneWidget);
    expect(topOf(tester, root), closeTo(0, 0.5));
    expect(isTinted(tester, root), isTrue);

    await tester.pumpAndSettle();
    expect(topOf(tester, root), closeTo(0, 0.5));
    expect(isTinted(tester, root), isFalse);
    expect(find.byTooltip('Collapse thread'), findsNothing);
  });

  testWidgets('a guide line lands on the comment it belongs to', (
    tester,
  ) async {
    final branch = comment('b', 'bob', 101, text: 'branch');
    final root = thread('a', [
      comment('early', 'erin', 100, text: 'early'),
      branch,
      for (var i = 1; i <= 25; i++)
        comment('r$i', 'user$i', 101 + i, text: '@bob reply $i'),
    ]);
    await pumpComments(tester, [root, ...others(15)]);
    await scrollBy(tester, 1000);
    expect(topOf(tester, branch), lessThan(-500));

    // The second line from the left hangs below bob's avatar.
    await tester.tapAt(const Offset(45, 300));
    await tester.pump();

    expect(branch.collapsed, isTrue);
    expect(root.collapsed, isFalse);
    expect(topOf(tester, branch), closeTo(0, 0.5));
    await tester.pumpAndSettle();
    expect(topOf(tester, branch), closeTo(0, 0.5));
  });

  testWidgets('a visible comment keeps its place when folded and opened', (
    tester,
  ) async {
    final root = thread('a', siblings(12));
    await pumpComments(tester, [root, ...others(15)]);
    await scrollBy(tester, 200);
    final reply = root.replies[4];
    final top = topOf(tester, reply);
    expect(top, inInclusiveRange(1, 600));

    await tester.tap(find.text('reply 5'));
    await tester.pump();
    expect(topOf(tester, reply), top);
    await tester.pump(const Duration(milliseconds: 60));
    expect(topOf(tester, reply), top);
    await tester.pumpAndSettle();
    expect(find.text('reply 5'), findsNothing);
    expect(topOf(tester, reply), top);
    expect(isTinted(tester, reply), isFalse);

    await tester.tap(rowOf(reply));
    await tester.pumpAndSettle();
    expect(find.text('reply 5'), findsOneWidget);
    expect(topOf(tester, reply), top);
  });

  testWidgets('collapsing the last thread does not leave a gap', (
    tester,
  ) async {
    final root = thread('a', siblings(25));
    await pumpComments(tester, [root]);
    await scrollBy(tester, 900);

    await tester.tap(find.byTooltip('Collapse thread'));
    await tester.pump();

    // What is left fits on the screen, so the list is back at its start.
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    expect(position.pixels, 0);
    final top = topOf(tester, root);
    expect(top, inInclusiveRange(0, 60));
    await tester.pumpAndSettle();
    expect(topOf(tester, root), top);
  });

  testWidgets('the floating button moves on to the next comment and back', (
    tester,
  ) async {
    final first = thread('a', siblings(25));
    final second = thread('b', [
      for (var i = 1; i <= 25; i++)
        comment('s$i', 'user$i', 100 + i, text: 'answer $i'),
    ]);
    await pumpComments(tester, [first, second, ...others(15)]);
    await scrollBy(tester, 900);

    await tester.tap(find.byTooltip('Next comment'));
    await tester.pumpAndSettle();
    expect(topOf(tester, second), closeTo(0, 0.5));
    expect(find.byTooltip('Next comment'), findsNothing);

    await scrollBy(tester, 900);
    await tester.longPress(find.byTooltip('Next comment'));
    await tester.pumpAndSettle();
    expect(topOf(tester, first), closeTo(0, 0.5));
  });

  testWidgets('collapse all folds every thread without loading replies', (
    tester,
  ) async {
    final unloaded = comment('u', 'uma', 100, text: 'root u', level: 1)
      ..childrenTotal = 7;
    final root = thread('a', siblings(3));
    final api = await pumpComments(tester, [root, unloaded, ...others(3)]);

    await tester.tap(find.text('Collapse all'));
    await tester.pumpAndSettle();

    expect(find.text('reply 1'), findsNothing);
    expect(find.text('root u'), findsNothing);
    expect(find.text('+3'), findsOneWidget);
    expect(find.text('+7'), findsOneWidget);
    expect(find.text('Collapse all'), findsNothing);

    await tester.tap(find.text('Expand all'));
    await tester.pumpAndSettle();

    expect(find.text('reply 1'), findsOneWidget);
    expect(find.text('View 7 replies'), findsOneWidget);
    expect(find.text('Collapse all'), findsOneWidget);
    expect(api.replyCalls, 0);
  });

  testWidgets('the first tap on a comment loads its replies', (tester) async {
    final root = Comment.fromJson({
      'commentId': 'a',
      'text': 'root a',
      'level': 1,
      'timestamp': 100,
      'childrenTotal': 2,
      'childrenUrl': 'id=a',
      'user': {'loginName': 'alice', 'accountId': 'a_alice'},
    });
    final api = await pumpComments(tester, [
      root,
    ], replyPage: CommentPage(siblings(2), null));

    await tester.tap(find.text('root a'));
    await tester.pumpAndSettle();
    expect(api.replyCalls, 1);
    expect(find.text('reply 2'), findsOneWidget);
    expect(find.text('View 2 replies'), findsNothing);

    await tester.tap(find.text('root a'));
    await tester.pumpAndSettle();
    expect(api.replyCalls, 1);
    expect(find.text('+2'), findsOneWidget);
  });

  testWidgets('more replies sorted in further up do not push the list', (
    tester,
  ) async {
    final root = thread('a', siblings(20))
      ..childrenTotal = 23
      ..childrenNext = 'cursor';
    await pumpComments(
      tester,
      [root, ...others(15)],
      replyPage: CommentPage([
        for (var i = 1; i <= 3; i++)
          comment('late$i', 'late$i', 200 + i, text: '@user1 late $i'),
      ], null),
    );
    final button = find.text('View 3 more replies');
    await scrollBy(tester, tester.getTopLeft(button).dy - 400);
    final last = root.replies.last;
    final top = topOf(tester, last);
    expect(top, inInclusiveRange(1, 600));

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(find.text('@user1 late 3'), findsOneWidget);
    expect(button, findsNothing);
    expect(topOf(tester, last), closeTo(top, 0.5));
  });

  testWidgets('a notified reply is revealed at any depth', (tester) async {
    final root = thread('deep', chain(12, parent: 'deep'))..collapsed = true;
    root.replies[5].collapsed = true;
    final target = root.replies.last;
    await pumpComments(tester, [
      ...others(40),
      root,
      ...others(15, prefix: 'p'),
    ], focusCommentId: target.id);

    expect(find.text('@u11 level 12'), findsOneWidget);
    expect(root.collapsed, isFalse);
    expect(root.replies[5].collapsed, isFalse);
    final top = topOf(tester, target);
    expect(top, greaterThanOrEqualTo(0));
    expect(top, lessThan(listHeight(tester) - 60));
    // The highlight has faded by the time everything settled.
    expect(isTinted(tester, target), isFalse);
  });

  testWidgets('a notified reply beyond the first page is loaded and revealed', (
    tester,
  ) async {
    final root = comment('root', 'alice', 100, text: 'root', level: 1)
      ..childrenTotal = 3;
    final replies = [
      comment('r1', 'bob', 110, text: 'first reply', parent: 'root'),
      comment('r2', 'carol', 120, text: '@bob second reply', parent: 'root'),
      comment('r3', 'dave', 130, text: '@carol anchored', parent: 'root'),
    ];
    await pumpComments(
      tester,
      [...others(30), root],
      anchored: {'r3': replies},
      focusCommentId: 'r3',
    );

    expect(find.text('@bob second reply'), findsOneWidget);
    expect(find.text('@carol anchored'), findsOneWidget);
    final top = topOf(tester, replies.last);
    expect(top, greaterThanOrEqualTo(0));
    expect(top, lessThan(listHeight(tester) - 60));
  });

  testWidgets('a posted reply is scrolled into view inside its branch', (
    tester,
  ) async {
    final posted = comment(
      'new',
      'me',
      500,
      text: '@u2 my answer',
      parent: 'a',
    );
    final root = thread('a', [
      ...chain(3),
      for (var i = 1; i <= 25; i++)
        comment('s$i', 'user$i', 200 + i, text: 'answer $i'),
    ]);
    await pumpComments(tester, [root, ...others(5)], posted: posted);

    await tester.tap(
      find.descendant(of: rowOf(root.replies[1]), matching: find.text('Reply')),
    );
    await tester.pump();
    expect(find.text('Replying to @u2'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'my answer');
    await tester.pump();
    // The reader moved on before sending.
    await scrollBy(tester, 1200);
    expect(topOf(tester, root.replies[1]), lessThan(0));

    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('Replying to @u2'), findsNothing);
    expect(find.text('@u2 my answer'), findsOneWidget);
    final top = topOf(tester, posted);
    expect(top, greaterThanOrEqualTo(0));
    expect(top, lessThan(listHeight(tester) - 60));
  });

  testWidgets('a reply can be cancelled', (tester) async {
    await pumpComments(tester, [thread('a', const [])]);

    await tester.tap(find.text('Reply'));
    await tester.pump();
    expect(find.text('Replying to @author_a'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel reply'));
    await tester.pump();
    expect(find.text('Replying to @author_a'), findsNothing);
    expect(find.text('Add a comment…'), findsOneWidget);
  });

  testWidgets('the next page of comments loads near the end of the list', (
    tester,
  ) async {
    final first = others(20);
    final api = await pumpComments(
      tester,
      first,
      next: 'cursor',
      // Comments move between pages, so the second one repeats the last.
      nextPage: CommentPage([first.last, ...others(20, prefix: 'n')], null),
    );
    expect(api.nextPageCalls, 0);

    await scrollBy(tester, 1000);

    expect(api.nextPageCalls, 1);
    expect(find.text('Load more comments'), findsNothing);
    await scrollBy(tester, 5000);
    expect(find.text('root n20'), findsOneWidget);
    expect(find.byType(CommentThread), findsWidgets);
    expect(api.nextPageCalls, 1);
  });

  testWidgets('a failed page waits for the reader to ask again', (
    tester,
  ) async {
    final api = await pumpComments(tester, others(20), next: 'cursor');

    await scrollBy(tester, 5000);
    expect(api.nextPageCalls, 1);
    await scrollBy(tester, -300);
    await scrollBy(tester, 5000);
    expect(api.nextPageCalls, 1);
    expect(find.text('Could not load more comments'), findsOneWidget);

    api.nextPage = CommentPage(others(5, prefix: 'n'), null);
    await tester.tap(find.text('Load more comments'));
    await tester.pumpAndSettle();
    expect(api.nextPageCalls, 2);
    expect(find.text('Could not load more comments'), findsNothing);
    expect(find.text('root n1'), findsOneWidget);
  });
}
