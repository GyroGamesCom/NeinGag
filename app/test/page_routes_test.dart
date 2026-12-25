import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/page_routes.dart';
import 'package:neingag/ui/post_media_hero.dart';
import 'package:neingag/ui/viewer/swipe_back_area.dart';

void main() {
  test('post detail transitions animate forward and backward', () {
    for (final transition in PostDetailTransition.values) {
      final route = PostDetailRoute<void>(
        transition: transition,
        builder: (_) => const SizedBox(),
      );
      expect(route.transitionDuration, greaterThan(Duration.zero));
      expect(route.reverseTransitionDuration, greaterThan(Duration.zero));
    }
  });

  testWidgets('post detail route animates in and back out smoothly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  PostDetailRoute<void>(
                    transition: PostDetailTransition.comments,
                    builder: (_) => const Scaffold(body: Text('viewer')),
                  ),
                ),
                child: const Text('feed'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('feed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-push: the viewer is already mounted while the feed is still visible.
    expect(find.text('viewer'), findsOneWidget);
    expect(find.text('feed'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('viewer'), findsOneWidget);

    Navigator.of(tester.element(find.text('viewer'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-pop: it must not vanish instantly.
    expect(find.text('viewer'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('viewer'), findsNothing);
    expect(find.text('feed'), findsOneWidget);
  });

  testWidgets('photo viewer shares a Hero flight with the feed card', (
    tester,
  ) async {
    final tag = Object();
    final post = Post.fromJson({
      'id': 'a',
      'type': 'Photo',
      'title': 'post a',
      'images': {
        'image700': {'url': 'https://example.com/a.jpg'},
      },
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  PostDetailRoute<void>(
                    transition: PostDetailTransition.media,
                    builder: (_) => Scaffold(
                      body: PostMediaHero(
                        tag: tag,
                        post: post,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
                child: PostMediaHero(
                  tag: tag,
                  post: post,
                  child: const SizedBox(width: 120, height: 90),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(PostMediaHeroShuttle), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(PostMediaHeroShuttle), findsNothing);

    Navigator.of(tester.element(find.byType(SizedBox).last)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(PostMediaHeroShuttle), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(PostMediaHeroShuttle), findsNothing);
  });

  group('swipe back', () {
    const viewer = ValueKey('viewer');

    Future<void> openViewer(WidgetTester tester, {bool canPop = true}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                PostDetailRoute<void>(
                  builder: (_) => PopScope(
                    canPop: canPop,
                    child: const SwipeBackArea(
                      child: Scaffold(key: viewer, body: SizedBox.expand()),
                    ),
                  ),
                ),
              ),
              child: const Text('feed'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('feed'));
      await tester.pumpAndSettle();
      expect(find.text('feed'), findsNothing);
    }

    Future<TestGesture> swipe(WidgetTester tester, double distance) async {
      final finger = await tester.startGesture(const Offset(100, 300));
      await finger.moveBy(const Offset(20, 0));
      await finger.moveBy(Offset(distance, 0));
      await tester.pump();
      return finger;
    }

    testWidgets('moves the page with the finger and shows the feed', (
      tester,
    ) async {
      await openViewer(tester);

      final finger = await swipe(tester, 35);
      expect(tester.getTopLeft(find.byKey(viewer)).dx, closeTo(35, 0.001));
      expect(find.text('feed'), findsOneWidget);

      // Not far enough: the page comes back.
      await finger.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(viewer)).dx, 0);
      expect(find.text('feed'), findsNothing);
    });

    testWidgets('a short swipe closes the page with the finger still down', (
      tester,
    ) async {
      await openViewer(tester);

      final finger = await swipe(tester, 45);
      expect(find.byKey(viewer), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(viewer), findsNothing);
      expect(find.text('feed'), findsOneWidget);

      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('feed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a scroll that began sideways does not close the page', (
      tester,
    ) async {
      await openViewer(tester);

      final finger = await tester.startGesture(const Offset(100, 300));
      await finger.moveBy(const Offset(20, 0));
      await finger.moveBy(const Offset(50, 80));
      await finger.up();
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.byKey(viewer)).dx, 0);
    });

    testWidgets('a flick closes the page after a short distance', (
      tester,
    ) async {
      await openViewer(tester);

      await tester.flingFrom(
        const Offset(100, 300),
        const Offset(150, 0),
        1500,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(viewer), findsNothing);
    });

    testWidgets('leaves a page that does not want to close alone', (
      tester,
    ) async {
      await openViewer(tester, canPop: false);

      final finger = await swipe(tester, 400);
      expect(tester.getTopLeft(find.byKey(viewer)).dx, 0);
      await finger.up();
      await tester.pumpAndSettle();

      expect(find.byKey(viewer), findsOneWidget);
    });
  });
}
