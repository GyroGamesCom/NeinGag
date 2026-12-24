import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/comments/comment_highlight.dart';
import 'package:neingag/ui/comments/comment_thread.dart';
import 'package:neingag/ui/comments/thread_layout.dart';
import 'package:provider/provider.dart';

class _FakeAppState extends AppState {
  @override
  AppUser? get user => null;
}

const _width = 360.0;

Comment comment(
  String id,
  String author,
  int timestamp, {
  String text = '',
  int level = 2,
  String parent = '',
  bool offensive = false,
  bool deleted = false,
}) {
  return Comment.fromJson({
    'commentId': id,
    'text': text,
    'level': level,
    'parent': parent,
    'timestamp': timestamp,
    'isOffensive': offensive ? 1 : 0,
    'isDeleted': deleted ? 1 : 0,
    'user': {'loginName': author, 'accountId': 'a_$author'},
  });
}

Comment thread(List<Comment> replies) {
  final root = comment('root', 'alice', 100, text: 'root', level: 1)
    ..childrenTotal = replies.length
    ..repliesLoaded = true;
  root.replies.addAll(replies);
  return root;
}

/// What the thread asked its page to do.
class ThreadCalls {
  final shownActions = <String>[];
  final openedUsers = <String>[];
  final revealed = <String>[];
  int loads = 0;
}

/// Shows [root] on a phone-sized screen and folds comments the way the page
/// does.
Future<ThreadCalls> pumpThread(
  WidgetTester tester,
  Comment root, {
  bool animate = false,
  bool hideOffensive = false,
}) async {
  tester.view.physicalSize = const Size(_width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final calls = ThreadCalls();
  CollapseMotion? motion;
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _FakeAppState(),
      child: MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              void setCollapsed(Comment comment, bool collapsed) {
                setState(() {
                  comment.collapsed = collapsed;
                  motion = animate ? CollapseMotion({comment}) : null;
                });
              }

              return CommentThread(
                node: buildCommentTree(root),
                hideOffensive: hideOffensive,
                motion: motion,
                onOpenUser: (user) => calls.openedUsers.add(user.handle),
                onToggle: (node) =>
                    setCollapsed(node.comment, !node.comment.collapsed),
                onCollapse: (node) => setCollapsed(node.comment, true),
                onVote: (_, _) {},
                onReply: (_) {},
                onLoadReplies: () => calls.loads++,
                onShowActions: (comment) => calls.shownActions.add(comment.id),
                onRevealOffensive: (comment) => calls.revealed.add(comment.id),
              );
            },
          ),
        ),
      ),
    ),
  );
  return calls;
}

Finder rowOf(Comment comment) => find.byKey(CommentRowKey(comment));

void main() {
  testWidgets('a tap folds a comment and its replies into one row', (
    tester,
  ) async {
    final root = thread([
      comment('first', 'bob', 110, text: 'first'),
      comment('second', 'carol', 120, text: '@bob second'),
      comment('third', 'dave', 130, text: 'third'),
    ]);
    await pumpThread(tester, root);

    expect(find.text('first'), findsOneWidget);
    expect(find.text('@bob second'), findsOneWidget);

    await tester.tap(find.text('first'));
    await tester.pump();

    // The body is gone too; the row only keeps a preview of it.
    expect(find.text('first'), findsNothing);
    expect(find.text('@bob second'), findsNothing);
    expect(find.text('root'), findsOneWidget);
    expect(find.text('third'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    expect(find.textContaining('first', findRichText: true), findsOneWidget);
    expect(tester.getSize(rowOf(root.replies.first)).height, lessThan(50));

    await tester.tap(find.text('+1'));
    await tester.pump();

    expect(find.text('first'), findsOneWidget);
    expect(find.text('@bob second'), findsOneWidget);
    expect(find.text('+1'), findsNothing);
  });

  testWidgets('a comment without replies folds as well', (tester) async {
    final root = thread([comment('first', 'bob', 110, text: 'first')]);
    await pumpThread(tester, root);

    await tester.tap(find.text('first'));
    await tester.pump();

    expect(root.replies.single.collapsed, isTrue);
    expect(find.text('first'), findsNothing);
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('opening a branch restores what was folded inside it', (
    tester,
  ) async {
    final root = thread([
      comment('first', 'bob', 110, text: 'first'),
      comment('second', 'carol', 120, text: '@bob second'),
      comment('third', 'dave', 130, text: '@carol third'),
    ]);
    await pumpThread(tester, root);

    await tester.tap(find.text('@bob second'));
    await tester.pump();
    await tester.tap(find.text('first'));
    await tester.pump();
    expect(find.text('+2'), findsOneWidget);

    await tester.tap(find.text('+2'));
    await tester.pump();

    expect(find.text('first'), findsOneWidget);
    expect(find.text('@bob second'), findsNothing);
    expect(find.text('+1'), findsOneWidget);
  });

  testWidgets('a guide line folds the comment it belongs to', (tester) async {
    final root = thread([
      comment('first', 'bob', 110, text: 'first'),
      comment('second', 'carol', 120, text: '@bob second'),
      comment('third', 'dave', 130, text: '@carol third'),
    ]);
    await pumpThread(tester, root);
    const layout = ThreadLayout(_width);
    final deepRow = tester.getCenter(rowOf(root.replies.last)).dy;

    // Three ancestors run past the last reply; the middle line is bob's.
    await tester.tapAt(Offset(layout.guideX(1), deepRow));
    await tester.pump();

    expect(root.replies[0].collapsed, isTrue);
    expect(root.collapsed, isFalse);
    expect(find.text('+2'), findsOneWidget);

    await tester.tap(find.text('+2'));
    await tester.pump();
    await tester.tapAt(Offset(layout.guideX(0), deepRow));
    await tester.pump();

    expect(root.collapsed, isTrue);
    expect(find.text('+3'), findsOneWidget);
  });

  testWidgets('a long chain stays inline and readable on a phone', (
    tester,
  ) async {
    final replies = [
      for (var i = 1; i <= 16; i++)
        comment(
          'd$i',
          'u$i',
          100 + i,
          text: i == 1 ? 'level 1' : '@u${i - 1} level $i',
        ),
    ];
    await pumpThread(tester, thread(replies));

    expect(find.text('Continue this thread'), findsNothing);
    for (var i = 1; i <= 16; i++) {
      final text = i == 1 ? 'level 1' : '@u${i - 1} level $i';
      expect(find.text(text), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(text)).dx,
        lessThanOrEqualTo(_width * 0.4),
      );
      // One short line of text needs one line on screen, however deep it is.
      expect(tester.getSize(find.text(text)).height, lessThan(30));
    }
  });

  testWidgets('names the answered comment once the indentation is capped', (
    tester,
  ) async {
    final depth = const ThreadLayout(_width).maxDepth + 1;
    final root = thread([
      for (var i = 1; i <= depth; i++)
        comment(
          'd$i',
          'user$i',
          100 + i,
          text: 'level $i',
          parent: i == 1 ? 'root' : 'd${i - 1}',
        ),
    ]);
    await pumpThread(tester, root);

    expect(find.text('level $depth'), findsOneWidget);
    // Only the capped row needs it; the others are visibly indented.
    expect(find.byIcon(Icons.reply), findsOneWidget);
    expect(find.text('@user${depth - 1}'), findsOneWidget);
  });

  testWidgets('holding a comment opens its menu and the avatar its author', (
    tester,
  ) async {
    final root = thread([comment('first', 'bob', 110, text: 'first')]);
    final calls = await pumpThread(tester, root);

    await tester.longPress(find.text('first'));
    await tester.pump();
    expect(calls.shownActions, ['first']);

    await tester.tap(
      find.descendant(
        of: rowOf(root.replies.single),
        matching: find.byType(CircleAvatar),
      ),
    );
    await tester.pump();
    expect(calls.openedUsers, ['bob']);
    expect(root.replies.single.collapsed, isFalse);
  });

  testWidgets('missing replies are requested from a row of their own', (
    tester,
  ) async {
    final root = comment('root', 'alice', 100, text: 'root', level: 1)
      ..childrenTotal = 3;
    final calls = await pumpThread(tester, root);

    expect(find.text('View 3 replies'), findsOneWidget);
    final height = tester.getSize(find.byType(CommentThread)).height;
    await tester.tap(find.text('View 3 replies'));
    expect(calls.loads, 1);

    // Loading shows a spinner without moving anything around it.
    root.loadingReplies = true;
    await pumpThread(tester, root);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('View 3 replies'), findsOneWidget);
    expect(tester.getSize(find.byType(CommentThread)).height, height);
  });

  testWidgets('masked and deleted comments keep their placeholders', (
    tester,
  ) async {
    final root = thread([
      comment('bad', 'bob', 110, text: 'rude words', offensive: true),
      comment('gone', 'carol', 120, text: 'old words', deleted: true),
    ]);
    final calls = await pumpThread(tester, root, hideOffensive: true);

    expect(find.text('rude words'), findsNothing);
    expect(find.text('Offensive comment hidden'), findsOneWidget);
    expect(find.text('[deleted]'), findsOneWidget);
    // Only the untouched root can still be answered.
    expect(find.text('Reply'), findsOneWidget);

    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(calls.revealed, ['bad']);

    // A folded row must not leak what the placeholder hides.
    root.replies.first.collapsed = true;
    await pumpThread(tester, root, hideOffensive: true);
    expect(find.textContaining('rude words', findRichText: true), findsNothing);
    expect(
      find.textContaining('Offensive comment hidden', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('folding shrinks smoothly without moving the top edge', (
    tester,
  ) async {
    final root = thread([
      comment('first', 'bob', 110, text: 'first'),
      comment('second', 'carol', 120, text: '@bob second'),
      comment('third', 'dave', 130, text: 'third'),
    ]);
    await pumpThread(tester, root, animate: true);
    final first = rowOf(root.replies[0]);
    final below = rowOf(root.replies[2]);
    final top = tester.getTopLeft(first).dy;
    final openTop = tester.getTopLeft(below).dy;

    await tester.tap(find.text('first'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    final movingTop = tester.getTopLeft(below).dy;
    expect(tester.getTopLeft(first).dy, top);
    expect(movingTop, lessThan(openTop));

    // Turning around half way must not lose or duplicate any row.
    await tester.tap(find.text('+1'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('@bob second'), findsOneWidget);
    expect(tester.getTopLeft(below).dy, openTop);

    await tester.tap(find.text('first'));
    await tester.pumpAndSettle();
    expect(find.text('@bob second'), findsNothing);
    expect(tester.getTopLeft(first).dy, top);
    expect(tester.getTopLeft(below).dy, lessThan(movingTop));
  });
}
