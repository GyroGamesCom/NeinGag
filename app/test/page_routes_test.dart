import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/page_routes.dart';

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
}
