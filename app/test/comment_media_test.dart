import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/settings.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/comment_media_page.dart';
import 'package:neingag/ui/media_player.dart';
import 'package:neingag/ui/viewer/zoomable_media.dart';
import 'package:provider/provider.dart';

import 'fake_video_platform.dart';

class _FakeAppState extends AppState {
  final SettingsStore _settings = SettingsStore();

  @override
  SettingsStore get settings => _settings;
}

Comment mediaComment({String? animated, String? video}) {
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
          if (video != null) 'video': {'url': video},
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

  testWidgets('animated MP4 comment media never loads the video as an image', (
    tester,
  ) async {
    final comment = Comment.fromJson({
      'commentId': 'c_mp4',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'ANIMATED',
            'image': {
              'url': 'https://example.com/still.jpg',
              'webpUrl': 'https://example.com/still.webp',
              'width': 460,
              'height': 816,
            },
            'animated': {'url': 'https://example.com/animated_700wv_0.mp4'},
            'video': {'url': 'https://example.com/animated_700wv_0.mp4'},
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    await pumpMedia(tester, comment);

    expect(imageUrls(tester), ['https://example.com/still.webp']);
  });

  testWidgets('animated MP4 comment thumbnail shows a video play badge', (
    tester,
  ) async {
    final comment = Comment.fromJson({
      'commentId': 'c_mp4',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'ANIMATED',
            'image': {
              'url': 'https://example.com/still.jpg',
              'webpUrl': 'https://example.com/still.webp',
            },
            'animated': {'url': 'https://example.com/animated.mp4'},
            'video': {'url': 'https://example.com/animated.mp4'},
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CommentMediaThumbnail(comment: comment)),
      ),
    );

    expect(find.text('GIF'), findsNothing);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(imageUrls(tester), ['https://example.com/still.webp']);
  });

  group('full screen', () {
    /// Lets a gesture come to rest. The loading spinner never stops, so
    /// `pumpAndSettle` would not return.
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
    }

    Future<void> openMedia(WidgetTester tester, [Comment? comment]) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: _FakeAppState(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    openCommentMedia(context, comment ?? mediaComment()),
                child: const Text('thread'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('thread'));
      await settle(tester);
      expect(find.byType(CommentMediaPage), findsOneWidget);
    }

    for (final (direction, start, drag) in const [
      ('down', Offset(400, 200), Offset(0, 240)),
      ('up', Offset(400, 400), Offset(0, -240)),
      ('right', Offset(100, 300), Offset(420, 0)),
    ]) {
      testWidgets('dragging $direction closes the media', (tester) async {
        await openMedia(tester);

        await tester.dragFrom(start, drag);
        await settle(tester);

        expect(find.byType(CommentMediaPage), findsNothing);
        expect(find.text('thread'), findsOneWidget);
      });
    }

    Future<void> doubleTap(WidgetTester tester) async {
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(400, 300));
      await settle(tester);
    }

    double opacityOf(WidgetTester tester, Finder finder) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: finder, matching: find.byType(AnimatedOpacity)),
        )
        .opacity;

    testWidgets('a tap shows and hides the close button', (tester) async {
      await openMedia(tester);
      final close = find.byTooltip('Close');
      expect(opacityOf(tester, close), 0);

      await tester.tapAt(const Offset(400, 300));
      await settle(tester);
      expect(opacityOf(tester, close), 1);

      await tester.tapAt(const Offset(400, 300));
      await settle(tester);
      expect(opacityOf(tester, close), 0);
    });

    testWidgets('a GIF with a video version behaves like a video', (
      tester,
    ) async {
      FakeVideoPlatform.install();
      await openMedia(
        tester,
        mediaComment(
          animated: 'https://example.com/a.gif',
          video: 'https://example.com/a.mp4',
        ),
      );
      final player = tester.state<GagVideoPlayerState>(
        find.byType(GagVideoPlayer),
      );
      expect(player.isPlaying, isTrue);
      expect(opacityOf(tester, find.byType(Slider)), 0);
      expect(opacityOf(tester, find.byTooltip('Close')), 0);

      for (final playing in [false, true]) {
        await doubleTap(tester);
        expect(player.isPlaying, playing);
        expect(opacityOf(tester, find.byType(Slider)), 0);
      }

      await tester.tapAt(const Offset(400, 200));
      await settle(tester);
      expect(opacityOf(tester, find.byType(Slider)), 1);
      expect(opacityOf(tester, find.byTooltip('Close')), 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('a GIF without a video version can be paused as well', (
      tester,
    ) async {
      await openMedia(
        tester,
        mediaComment(animated: 'https://example.com/a.gif'),
      );
      bool animates() => TickerMode.valuesOf(
        tester.element(find.byType(CachedNetworkImage).first),
      ).enabled;
      expect(animates(), isTrue);

      for (final playing in [false, true]) {
        await doubleTap(tester);
        expect(animates(), playing);
        expect(
          find.byIcon(Icons.play_arrow),
          playing ? findsNothing : findsOneWidget,
        );
        expect(opacityOf(tester, find.byTooltip('Close')), 0);
      }
      expect(
        tester.state<ZoomableMediaState>(find.byType(ZoomableMedia)).view.scale,
        1,
      );
    });

    testWidgets('a short drag keeps the media open', (tester) async {
      await openMedia(tester);

      await tester.dragFrom(const Offset(400, 200), const Offset(0, 90));
      await settle(tester);

      expect(find.byType(CommentMediaPage), findsOneWidget);
    });

    testWidgets('a zoomed picture is panned instead of closed', (tester) async {
      await openMedia(tester);
      const center = Offset(400, 300);

      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await settle(tester);
      final zoomed = tester.state<ZoomableMediaState>(
        find.byType(ZoomableMedia),
      );
      expect(zoomed.view.scale, closeTo(2.5, 0.001));

      await tester.dragFrom(center, const Offset(0, 240));
      await settle(tester);
      expect(find.byType(CommentMediaPage), findsOneWidget);
      expect(zoomed.view.center.dy, lessThan(0.5));
    });
  });
}
