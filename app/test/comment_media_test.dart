import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/comment_media_page.dart';

Comment mediaComment({String? animated}) {
  return Comment.fromJson({
    'commentId': 'c_media',
    'text': '',
    'attachments': [
      {
        'type': 'userMedia',
        'data': {
          'type': animated == null ? 'STATIC' : 'ANIMATED',
          'image': {
            'url': 'https://example.com/still.jpg',
            'webpUrl': 'https://example.com/still.webp',
            'width': 640,
            'height': 360,
          },
          if (animated != null) 'animated': {'url': animated},
        },
      },
    ],
    'user': {'accountId': '42', 'displayName': 'someone'},
  });
}

Future<void> pumpMedia(WidgetTester tester, Comment comment) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            height: 180,
            child: CommentMediaImage(comment: comment),
          ),
        ),
      ),
    ),
  );
}

Iterable<String> imageUrls(WidgetTester tester) => tester
    .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
    .map((image) => image.imageUrl);

void main() {
  testWidgets('GIF comment media loads the animation without a tap', (
    tester,
  ) async {
    await pumpMedia(
      tester,
      mediaComment(animated: 'https://example.com/animated.gif'),
    );

    expect(
      imageUrls(tester),
      containsAll(<String>[
        'https://example.com/still.webp',
        'https://example.com/animated.gif',
      ]),
    );
  });

  testWidgets('static comment media stays a single image', (tester) async {
    await pumpMedia(tester, mediaComment());

    expect(imageUrls(tester), ['https://example.com/still.webp']);
  });
}
