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

    // Tapping the vertical rail collapses the thread's replies.
    final railX =
        CommentTile.horizontalPadding + CommentTile.avatarRadius(0) - 1;
    final secondRowY = tester.getTopLeft(find.text('@bob second')).dy;
    await tester.tapAt(Offset(railX, secondRowY));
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
}
