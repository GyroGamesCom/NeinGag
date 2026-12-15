import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/comments/comment_thread.dart';
import 'package:neingag/ui/comments/comment_tile.dart';
import 'package:provider/provider.dart';

class _FakeAppState extends AppState {
  @override
  AppUser? get user => null;
}

Comment comment(
  String id,
  String author,
  int timestamp, {
  String text = '',
  int level = 2,
}) {
  return Comment.fromJson({
    'commentId': id,
    'text': text,
    'level': level,
    'timestamp': timestamp,
    'user': {'loginName': author, 'accountId': 'a_$author'},
  });
}

void main() {
  testWidgets('renders inferred nesting and collapses a sub-thread', (
    tester,
  ) async {
    final root = comment('root', 'alice', 100, text: 'root', level: 1)
      ..childrenTotal = 2;
    root.replies.addAll([
      comment('first', 'bob', 110, text: 'first'),
      comment('second', 'carol', 120, text: '@bob second'),
    ]);
    root.repliesLoaded = true;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(),
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                final node = buildCommentTree(root);
                return CommentThread(
                  node: node,
                  depth: 0,
                  hideOffensive: false,
                  onOpenUser: (_) {},
                  onToggleReplies: (node) {
                    setState(
                      () => node.comment.collapsed = !node.comment.collapsed,
                    );
                  },
                  onVote: (_, _) {},
                  onReply: (_) {},
                  onLoadReplies: (_, _) {},
                  onShowActions: (_) {},
                  onRevealOffensive: (_) {},
                  onContinueThread: (_) {},
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('root'), findsOneWidget);
    expect(find.text('first'), findsOneWidget);
    expect(find.text('@bob second'), findsOneWidget);

    // The root rail ends at its only direct reply, so it does not continue
    // down beside the nested reply underneath.
    final railX =
        CommentTile.horizontalPadding + CommentTile.avatarRadius(0) - 1;
    final secondRowY = tester.getTopLeft(find.text('@bob second')).dy;
    await tester.tapAt(Offset(railX, secondRowY));
    await tester.pump();
    expect(find.text('@bob second'), findsOneWidget);

    // Tapping the vertical rail where it joins the direct reply collapses the
    // thread's replies.
    final firstRowTop =
        tester.getTopLeft(find.text('bob')).dy - CommentTile.verticalPadding;
    await tester.tapAt(Offset(railX, firstRowTop + 8));
    await tester.pump();
    expect(find.text('@bob second'), findsNothing);
    expect(find.text('first'), findsNothing);
    expect(find.text('Show 2 replies'), findsOneWidget);

    // Expanding again restores the replies and the rail stays tappable.
    await tester.tap(find.text('Show 2 replies'));
    await tester.pump();
    expect(find.text('@bob second'), findsOneWidget);

    // The nested one-child row says "Hide reply"; the root says "Hide
    // replies". Tapping the nested control must only close that sub-thread.
    expect(find.text('Hide replies'), findsOneWidget);
    expect(find.text('Hide reply'), findsOneWidget);
    await tester.tap(find.text('Hide reply'));
    await tester.pump();

    expect(find.text('@bob second'), findsNothing);
    expect(find.text('first'), findsOneWidget);
    expect(find.text('Show 1 reply'), findsOneWidget);
  });

  testWidgets('rail continues past earlier replies and ends at the last one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const firstText =
        'first reply with enough words that it wraps across several lines';
    const secondText =
        'second reply with enough words that it also wraps across lines';
    final root = comment('root', 'alice', 100, text: 'root', level: 1)
      ..childrenTotal = 2;
    root.replies.addAll([
      comment('first', 'bob', 110, text: firstText),
      comment('second', 'carol', 120, text: secondText),
    ]);
    root.repliesLoaded = true;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(),
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return CommentThread(
                  node: buildCommentTree(root),
                  depth: 0,
                  hideOffensive: false,
                  onOpenUser: (_) {},
                  onToggleReplies: (node) {
                    setState(
                      () => node.comment.collapsed = !node.comment.collapsed,
                    );
                  },
                  onVote: (_, _) {},
                  onReply: (_) {},
                  onLoadReplies: (_, _) {},
                  onShowActions: (_) {},
                  onRevealOffensive: (_) {},
                  onContinueThread: (_) {},
                );
              },
            ),
          ),
        ),
      ),
    );

    final railX =
        CommentTile.horizontalPadding + CommentTile.avatarRadius(0) - 1;
    final firstTop =
        tester.getTopLeft(find.text('bob')).dy - CommentTile.verticalPadding;
    final secondTop =
        tester.getTopLeft(find.text('carol')).dy - CommentTile.verticalPadding;

    // The rail runs alongside the whole first reply because another reply
    // follows it.
    await tester.tapAt(Offset(railX, firstTop + (secondTop - firstTop) / 2));
    await tester.pump();
    expect(find.text(secondText), findsNothing);
    expect(find.text('Show 2 replies'), findsOneWidget);

    await tester.tap(find.text('Show 2 replies'));
    await tester.pump();
    expect(find.text(secondText), findsOneWidget);

    // The rail stops at the last reply's avatar branch, so tapping below it
    // does not collapse the thread.
    final secondBodyBottom = tester.getBottomLeft(find.text(secondText)).dy;
    await tester.tapAt(Offset(railX, secondBodyBottom));
    await tester.pump();
    expect(find.text(secondText), findsOneWidget);

    final secondTopAfterExpand =
        tester.getTopLeft(find.text('carol')).dy - CommentTile.verticalPadding;
    await tester.tapAt(Offset(railX, secondTopAfterExpand + 8));
    await tester.pump();
    expect(find.text(secondText), findsNothing);
    expect(find.text('Show 2 replies'), findsOneWidget);
  });

  testWidgets('stops nesting at the cutoff and offers Continue this thread', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final root = comment('root', 'alice', 100, text: 'root', level: 1)
      ..childrenTotal = 4;
    root.replies.addAll([
      comment('d1', 'bob', 110, text: 'depth one'),
      comment('d2', 'carol', 120, text: '@bob depth two'),
      comment('d3', 'dave', 130, text: '@carol depth three'),
      comment('d4', 'erin', 140, text: '@dave depth four'),
    ]);
    root.repliesLoaded = true;
    final continued = <String>[];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(),
        child: MaterialApp(
          home: Scaffold(
            body: CommentThread(
              node: buildCommentTree(root),
              depth: 0,
              hideOffensive: false,
              onOpenUser: (_) {},
              onToggleReplies: (_) {},
              onVote: (_, _) {},
              onReply: (_) {},
              onLoadReplies: (_, _) {},
              onShowActions: (_) {},
              onRevealOffensive: (_) {},
              onContinueThread: (node) => continued.add(node.comment.id),
            ),
          ),
        ),
      ),
    );

    expect(find.text('depth one'), findsOneWidget);
    expect(find.text('@bob depth two'), findsOneWidget);
    expect(find.text('@carol depth three'), findsNothing);
    expect(find.text('@dave depth four'), findsNothing);
    expect(find.text('Continue this thread'), findsOneWidget);
    // The cutoff row delegates its replies to the link instead of showing
    // inline expand/collapse controls. Only the root and depth-one rows have
    // "Hide replies" buttons; the depth-two row does not.
    expect(find.text('Hide replies'), findsNWidgets(2));

    // The cutoff row still leaves readable width on a 360dp phone: its body
    // stays on one line and the link fits inside the screen.
    expect(tester.getSize(find.text('@bob depth two')).height, lessThan(30));
    expect(
      tester.getRect(find.text('Continue this thread')).right,
      lessThanOrEqualTo(360),
    );

    await tester.tap(find.text('Continue this thread'));
    expect(continued, ['d2']);
  });
}
