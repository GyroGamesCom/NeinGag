import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/db.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/comments_page.dart';
import 'package:neingag/ui/horizontal_swipe_detector.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _FakeApi extends Api {
  _FakeApi(super.prefs, this._comments);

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

Comment comment(
  String id,
  String author,
  int timestamp, {
  required String text,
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

Post post() => Post.fromJson({
  'id': 'p1',
  'type': 'Photo',
  'title': 'post',
  'images': {
    'image700': {'url': 'https://example.com/p.jpg'},
  },
});

void main() {
  testWidgets('Continue this thread focuses the deep replies and goes back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore();
    await settings.load();

    final root = comment('root', 'alice', 100, text: 'root', level: 1)
      ..childrenTotal = 4;
    root.replies.addAll([
      comment('d1', 'bob', 110, text: 'depth one'),
      comment('d2', 'carol', 120, text: '@bob depth two'),
      comment('d3', 'dave', 130, text: '@carol depth three'),
      comment('d4', 'erin', 140, text: '@dave depth four'),
    ]);
    root.repliesLoaded = true;

    var outerSwipes = 0;
    var threadFocused = false;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _FakeAppState(settings, _FakeApi(prefs, [root])),
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => HorizontalSwipeDetector(
                direction: SwipeDirection.right,
                enabled: !threadFocused,
                ignoreLeftEdge: 24,
                onSwipe: () => outerSwipes++,
                child: CommentsPage(
                  post: post(),
                  embedded: true,
                  onThreadFocusChanged: (focused) =>
                      setState(() => threadFocused = focused),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('root'), findsOneWidget);
    expect(find.text('depth one'), findsOneWidget);
    expect(find.text('@bob depth two'), findsOneWidget);
    expect(find.text('@carol depth three'), findsNothing);
    expect(find.text('@dave depth four'), findsNothing);
    expect(find.text('Continue this thread'), findsOneWidget);

    await tester.tap(find.text('Continue this thread'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Back to all comments'), findsOneWidget);
    expect(find.text('Thread'), findsOneWidget);
    expect(find.text('root'), findsNothing);
    expect(find.text('depth one'), findsNothing);
    expect(find.text('@bob depth two'), findsOneWidget);
    expect(find.text('@carol depth three'), findsOneWidget);
    expect(find.text('@dave depth four'), findsOneWidget);
    expect(find.text('Continue this thread'), findsNothing);

    await tester.tap(find.byTooltip('Back to all comments'));
    await tester.pumpAndSettle();

    expect(find.text('root'), findsOneWidget);
    expect(find.text('depth one'), findsOneWidget);
    expect(find.text('@bob depth two'), findsOneWidget);
    expect(find.text('@carol depth three'), findsNothing);
    expect(find.text('Continue this thread'), findsOneWidget);

    // The system back action returns to all comments before leaving the post.
    await tester.tap(find.text('Continue this thread'));
    await tester.pumpAndSettle();
    expect(find.text('@carol depth three'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('root'), findsOneWidget);
    expect(find.text('@carol depth three'), findsNothing);
    expect(find.byTooltip('Back to all comments'), findsNothing);

    // Swiping right inside the focused thread exits it instead of triggering
    // the host's own right swipe.
    await tester.tap(find.text('Continue this thread'));
    await tester.pumpAndSettle();
    expect(threadFocused, isTrue);
    await tester.dragFrom(
      tester.getCenter(find.byType(CommentsPage)),
      const Offset(140, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('root'), findsOneWidget);
    expect(find.text('@carol depth three'), findsNothing);
    expect(find.byTooltip('Back to all comments'), findsNothing);
    expect(outerSwipes, 0);

    // Once back on the full list, a right swipe belongs to the host again.
    await tester.dragFrom(
      tester.getCenter(find.byType(CommentsPage)),
      const Offset(140, 0),
    );
    await tester.pumpAndSettle();
    expect(outerSwipes, 1);
  });
}
