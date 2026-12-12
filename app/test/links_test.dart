import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/links.dart';
import 'package:neingag/ui/widgets.dart';

void main() {
  test('leaves plain text alone', () {
    final segments = splitTextLinks('just a regular comment');

    expect(segments, hasLength(1));
    expect(segments.single.text, 'just a regular comment');
    expect(segments.single.isLink, isFalse);
  });

  test('finds http and https links', () {
    final segments = splitTextLinks(
      'see https://example.com/a?x=1&y=2 and http://example.org',
    );

    final links = segments.where((s) => s.isLink).toList();
    expect(links.map((s) => s.url), [
      'https://example.com/a?x=1&y=2',
      'http://example.org',
    ]);
  });

  test('normalises www links and bare domains', () {
    final segments = splitTextLinks('www.example.com and 9gag.com/gag/abc');

    final links = segments.where((s) => s.isLink).toList();
    expect(links.map((s) => s.url), [
      'https://www.example.com',
      'https://9gag.com/gag/abc',
    ]);
  });

  test('stops at trailing sentence punctuation', () {
    final segments = splitTextLinks('Read (https://example.com/foo), ok!');

    final link = segments.firstWhere((s) => s.isLink);
    expect(link.text, 'https://example.com/foo');
    expect(link.url, 'https://example.com/foo');
  });

  test('keeps balanced parentheses in a link', () {
    final segments = splitTextLinks(
      'https://en.wikipedia.org/wiki/Flutter_(software)',
    );

    final link = segments.firstWhere((s) => s.isLink);
    expect(link.url, 'https://en.wikipedia.org/wiki/Flutter_(software)');
  });

  test('does not link email addresses', () {
    final segments = splitTextLinks('mail me at someone@example.com');

    expect(segments.where((s) => s.isLink), isEmpty);
  });

  test('finds multiple links in one comment', () {
    final segments = splitTextLinks('a https://a.com b www.b.org c');

    expect(segments.map((s) => s.text), [
      'a ',
      'https://a.com',
      ' b ',
      'www.b.org',
      ' c',
    ]);
    expect(segments.where((s) => s.isLink), hasLength(2));
  });

  testWidgets('LinkText attaches tap recognizers to links only', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          (call) async {
            calls.add(call);
            return false;
          },
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            null,
          ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LinkText('go to https://example.com or www.example.org'),
        ),
      ),
    );

    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byType(LinkText),
        matching: find.byType(RichText),
      ),
    );
    final links = <TextSpan>[];
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.recognizer != null) {
        links.add(span);
      }
      return true;
    });

    expect(links.map((span) => span.text), [
      'https://example.com',
      'www.example.org',
    ]);

    (links.first.recognizer! as TapGestureRecognizer).onTap!();
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method), contains('launch'));
    expect(calls.map((call) => (call.arguments as Map)['url']), [
      'https://example.com',
    ]);
    expect(find.textContaining('Could not open'), findsOneWidget);
  });
}
