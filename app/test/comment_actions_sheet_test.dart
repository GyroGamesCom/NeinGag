import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/comments/comment_actions_sheet.dart';

class _SheetResult {
  String? action;
}

Comment comment({bool media = false, bool deleted = false}) {
  return Comment.fromJson({
    'commentId': 'c_1',
    'text': 'hello',
    'isDeleted': deleted ? 1 : 0,
    if (media)
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'STATIC',
            'image': {'url': 'https://example.com/pic.jpg'},
          },
        },
      ],
    'user': {'accountId': '42', 'displayName': 'someone'},
  });
}

/// Opens the sheet from a button and keeps the action it pops with.
Future<_SheetResult> _openSheet(WidgetTester tester, Comment value) async {
  final result = _SheetResult();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result.action = await showCommentActionsSheet(
                context: context,
                comment: value,
                canReport: false,
                canBlock: false,
                canCopyText: true,
                canDelete: false,
                canEdit: false,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('offers Download media for a comment with an attachment', (
    tester,
  ) async {
    final result = await _openSheet(tester, comment(media: true));

    expect(find.text('Download media'), findsOneWidget);

    await tester.tap(find.text('Download media'));
    await tester.pumpAndSettle();

    expect(find.text('Download media'), findsNothing);
    expect(result.action, 'download');
  });

  testWidgets('hides Download media for text-only comments', (tester) async {
    await _openSheet(tester, comment());

    expect(find.text('Download media'), findsNothing);
  });

  testWidgets('hides Download media for deleted comments', (tester) async {
    await _openSheet(tester, comment(media: true, deleted: true));

    expect(find.text('Download media'), findsNothing);
  });

  testWidgets('opens the author from the sheet', (tester) async {
    final result = await _openSheet(tester, comment());

    await tester.tap(find.text('View profile'));
    await tester.pumpAndSettle();

    expect(result.action, 'profile');
  });
}
