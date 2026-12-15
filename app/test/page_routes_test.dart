import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/page_routes.dart';
import 'package:neingag/ui/post_media_hero.dart';

void main() {
  test('instant page route has no transition in either direction', () {
    final route = InstantPageRoute<void>(builder: (_) => const SizedBox());
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
  });

  testWidgets('pops back immediately', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              InstantPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('viewer')),
              ),
            ),
            child: const Text('feed'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('feed'));
    await tester.pump();
    expect(find.text('viewer'), findsOneWidget);

    Navigator.of(tester.element(find.text('viewer'))).pop();
    await tester.pump();
    expect(find.text('viewer'), findsNothing);
    expect(find.text('feed'), findsOneWidget);
  });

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
    // Mid-pop: it must not vanish instantly like InstantPageRoute did.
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
}
