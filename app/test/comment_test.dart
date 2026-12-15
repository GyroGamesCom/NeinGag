import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';

void main() {
  test('wraps an uploaded image for the comment endpoint', () {
    const upload = CommentMediaUpload(
      sourceMeta:
          '{"type":"STATIC","image":{"url":"https://example.com/a.jpg"}}',
      hash: 'h_1',
    );

    expect(
      upload.userMedia,
      '[{"type":"STATIC","image":{"url":"https://example.com/a.jpg"}}]',
    );
    expect(upload.hash, 'h_1');
  });

  test('parses a text comment', () {
    final comment = Comment.fromJson({
      'commentId': 'c_1',
      'parent': 'c_0',
      'text': 'Hello world',
      'mediaText': 'Hello world',
      'timestamp': 1797000000,
      'likeCount': 4,
      'dislikeCount': 1,
      'level': 1,
      'user': {'accountId': '42', 'userId': 'u_42', 'displayName': 'someone'},
    });

    expect(comment.id, 'c_1');
    expect(comment.text, 'Hello world');
    expect(comment.mediaUrl, '');
    expect(comment.level, 1);
    expect(comment.likeCount, 4);
    expect(comment.dislikeCount, 1);
    expect(comment.voteState, 0);
    expect(comment.followingThread, isFalse);
    expect(comment.user.handle, 'someone');
  });

  test('replies to a subcomment stay in the top-level thread', () {
    final topLevel = Comment.fromJson({
      'commentId': 'c_1',
      'parent': 'c_root',
      'text': 'top level',
      'level': 1,
      'user': {'accountId': '42', 'displayName': 'someone'},
    });
    final subcomment = Comment.fromJson({
      'commentId': 'c_2',
      'parent': 'c_1',
      'text': 'a reply',
      'level': 2,
      'user': {'accountId': '43', 'displayName': 'other'},
    });
    final orphan = Comment.fromJson({
      'commentId': 'c_3',
      'text': 'no parent',
      'level': 2,
      'user': {'accountId': '43', 'displayName': 'other'},
    });
    final addressed = Comment.fromJson({
      'commentId': 'c_4',
      'parent': 'c_1',
      'text': '@other a reply',
      'level': 2,
      'user': {'accountId': '43', 'displayName': 'other'},
    });

    expect(topLevel.replyParent, 'c_1');
    expect(subcomment.replyParent, 'c_1');
    // A subcomment without a parent falls back to itself; the API flattens it.
    expect(orphan.replyParent, 'c_3');

    expect(topLevel.replyText('hello'), 'hello');
    expect(subcomment.replyText('hello'), '@other hello');
    expect(subcomment.replyText('@other hello'), '@other hello');
    expect(subcomment.replyText('@Other hello'), '@Other hello');

    // Editing keeps the mention the reply was written against.
    expect(addressed.editText('new body'), '@other new body');
    expect(addressed.editText('@other new body'), '@other new body');
    expect(addressed.editText('@Other new body'), '@Other new body');
    expect(addressed.editText('@someone else body'), '@someone else body');
    expect(subcomment.editText('new body'), 'new body');
    expect(topLevel.editText('plain edit'), 'plain edit');
    expect(orphan.editText('no mention to keep'), 'no mention to keep');

    // A delete-and-repost edit keeps the same level and thread.
    expect(topLevel.repostParent, '');
    expect(subcomment.repostParent, 'c_1');
    expect(orphan.repostParent, '');
  });

  test('comment votes toggle between up, down and clear', () {
    final comment = Comment.fromJson({
      'commentId': 'c_8',
      'text': 'ok',
      'likeCount': 10,
      'dislikeCount': 2,
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.voteState, 0);

    comment.applyVote(1);
    expect(comment.voteState, 1);
    expect(comment.likeCount, 11);
    expect(comment.dislikeCount, 2);

    comment.applyVote(1);
    expect(comment.voteState, 0);
    expect(comment.likeCount, 10);

    comment.applyVote(-1);
    expect(comment.voteState, -1);
    expect(comment.likeCount, 10);
    expect(comment.dislikeCount, 3);

    // Switching directly from down to up moves one count to the other side.
    comment.applyVote(1);
    expect(comment.voteState, 1);
    expect(comment.likeCount, 11);
    expect(comment.dislikeCount, 2);

    // Tapping the active vote again clears it.
    comment.applyVote(1);
    expect(comment.voteState, 0);
    expect(comment.likeCount, 10);
    expect(comment.dislikeCount, 2);
  });

  test('extracts an image from a user media attachment', () {
    final comment = Comment.fromJson({
      'commentId': 'c_2',
      'text': '',
      'timestamp': 1797000000,
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'STATIC',
            'image': {
              'url': 'https://example.com/media.jpg',
              'webpUrl': 'https://example.com/media.webp',
            },
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.text, '');
    expect(comment.mediaUrl, 'https://example.com/media.webp');
  });

  test('extracts an image from comment media metadata', () {
    final comment = Comment.fromJson({
      'commentId': 'c_3',
      'text': '',
      'media': [
        {
          'imageMetaByType': {
            'type': 'STATIC',
            'image': {'url': 'https://example.com/other.jpg'},
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.mediaUrl, 'https://example.com/other.jpg');
  });

  test('parses large and animated comment media with its aspect ratio', () {
    final comment = Comment.fromJson({
      'commentId': 'c_4',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'ANIMATED',
            'image': {
              'url': 'https://example.com/still.jpg',
              'webpUrl': 'https://example.com/still.webp',
              'width': 640,
              'height': 360,
            },
            'imageXLarge': {'url': 'https://example.com/large.jpg'},
            'animated': {'url': 'https://example.com/animated.gif'},
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.hasMedia, isTrue);
    expect(comment.mediaUrl, 'https://example.com/still.webp');
    expect(comment.mediaFullUrl, 'https://example.com/large.jpg');
    expect(comment.mediaAnimatedUrl, 'https://example.com/animated.gif');
    expect(comment.mediaAspectRatio, closeTo(640 / 360, 0.0001));
  });

  test('treats an animated comment delivered as MP4 as a video', () {
    final comment = Comment.fromJson({
      'commentId': 'c_animated_mp4',
      'type': 'userMedia',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'ANIMATED',
            'image': {
              'width': 460,
              'height': 816,
              'url': 'https://example.com/still.jpg',
              'webpUrl': 'https://example.com/still.webp',
            },
            'animated': {
              'width': 460,
              'height': 816,
              'url': 'https://example.com/animated_700wv_0.mp4',
            },
            'video': {
              'width': 460,
              'height': 816,
              'url': 'https://example.com/animated_700wv_0.mp4',
            },
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.hasMedia, isTrue);
    expect(comment.hasVideo, isTrue);
    expect(comment.mediaUrl, 'https://example.com/still.webp');
    expect(comment.mediaAnimatedUrl, isEmpty);
    expect(comment.mediaVideoUrl, 'https://example.com/animated_700wv_0.mp4');
    expect(comment.mediaAspectRatio, closeTo(460 / 816, 0.0001));
    expect(
      comment.downloadableMediaUrl,
      'https://example.com/animated_700wv_0.mp4',
    );
    expect(comment.downloadableMediaIsVideo, isTrue);
  });

  test(
    'takes an animated MP4 from the animated block when video is absent',
    () {
      final comment = Comment.fromJson({
        'commentId': 'c_animated_mp4_only',
        'text': '',
        'attachments': [
          {
            'type': 'userMedia',
            'data': {
              'type': 'ANIMATED',
              'image': {'url': 'https://example.com/still.jpg'},
              'animated': {'url': 'https://example.com/clip.mp4'},
            },
          },
        ],
        'user': {'accountId': '42', 'displayName': 'someone'},
      });

      expect(comment.mediaUrl, 'https://example.com/still.jpg');
      expect(comment.mediaAnimatedUrl, isEmpty);
      expect(comment.mediaVideoUrl, 'https://example.com/clip.mp4');
      expect(comment.hasVideo, isTrue);
    },
  );

  test('downloads the original GIF of an animated comment', () {
    final comment = Comment.fromJson({
      'commentId': 'c_gif',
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
            'animated': {
              'url': 'https://example.com/animated.gif',
              'webpUrl': 'https://example.com/animated.webp',
            },
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    // Playback keeps using the smaller animated webp, the download takes the
    // GIF so it animates in every gallery app.
    expect(comment.mediaAnimatedUrl, 'https://example.com/animated.webp');
    expect(comment.mediaGifUrl, 'https://example.com/animated.gif');
    expect(comment.downloadableMediaUrl, 'https://example.com/animated.gif');
    expect(comment.downloadableMediaIsVideo, isFalse);
  });

  test('downloads the largest still of an image comment', () {
    final comment = Comment.fromJson({
      'commentId': 'c_still',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'STATIC',
            'image': {
              'url': 'https://example.com/still.jpg',
              'webpUrl': 'https://example.com/still.webp',
            },
            'imageXLarge': {'url': 'https://example.com/large.jpg'},
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.downloadableMediaUrl, 'https://example.com/large.jpg');
    expect(comment.downloadableMediaIsVideo, isFalse);
  });

  test('downloads the MP4 of a video comment', () {
    final comment = Comment.fromJson({
      'commentId': 'c_clip',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'VIDEO',
            'video': {
              'url': 'https://example.com/clip.mp4',
              'webpUrl': 'https://example.com/poster.webp',
            },
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.downloadableMediaUrl, 'https://example.com/clip.mp4');
    expect(comment.downloadableMediaIsVideo, isTrue);
  });

  test('parses a video comment with its poster frame', () {
    final comment = Comment.fromJson({
      'commentId': 'c_video',
      'text': '',
      'media': [
        {
          'imageMetaByType': {
            'type': 'VIDEO',
            'video': {
              'url': 'https://example.com/clip.mp4',
              'webpUrl': 'https://example.com/poster.webp',
              'width': 1280,
              'height': 720,
            },
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.hasMedia, isTrue);
    expect(comment.hasVideo, isTrue);
    expect(comment.mediaVideoUrl, 'https://example.com/clip.mp4');
    expect(comment.mediaUrl, 'https://example.com/poster.webp');
    expect(comment.mediaAspectRatio, closeTo(1280 / 720, 0.0001));
  });

  test('keeps the video URL away from the image loader without a poster', () {
    final comment = Comment.fromJson({
      'commentId': 'c_video_no_poster',
      'text': '',
      'attachments': [
        {
          'type': 'userMedia',
          'data': {
            'type': 'VIDEO',
            'video': {'url': 'https://example.com/clip.mp4'},
          },
        },
      ],
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(comment.hasMedia, isTrue);
    expect(comment.hasVideo, isTrue);
    expect(comment.mediaVideoUrl, 'https://example.com/clip.mp4');
    expect(comment.mediaUrl, '');
  });

  test('parses offensive and sensitive comment flags', () {
    final hidden = Comment.fromJson({
      'commentId': 'c_5',
      'text': 'edgy',
      'isOffensive': 1,
      'isSensitive': 1,
      'user': {'accountId': '42', 'displayName': 'someone'},
    });
    final collapsed = Comment.fromJson({
      'commentId': 'c_6',
      'text': 'edgy too',
      'isOffensive': 2,
      'user': {'accountId': '42', 'displayName': 'someone'},
    });
    final normal = Comment.fromJson({
      'commentId': 'c_7',
      'text': 'fine',
      'isOffensive': 0,
      'user': {'accountId': '42', 'displayName': 'someone'},
    });

    expect(hidden.offensiveLevel, 1);
    expect(hidden.isOffensive, isTrue);
    expect(hidden.isSensitive, isTrue);
    expect(collapsed.offensiveLevel, 2);
    expect(collapsed.isOffensive, isTrue);
    expect(normal.isOffensive, isFalse);
  });

  test('recognises comments written by the signed-in account', () {
    final comment = Comment.fromJson({
      'commentId': 'c_mine',
      'text': 'hello',
      'user': {'accountId': 'a_1', 'userId': 'u_1', 'displayName': 'me'},
    });

    expect(comment.isOwnedBy(const AppUser(userId: 'u_1')), isTrue);
    expect(comment.isOwnedBy(const AppUser(accountId: 'a_1')), isTrue);
    expect(comment.isOwnedBy(const AppUser(accountId: 'a_2')), isFalse);
    expect(comment.isOwnedBy(null), isFalse);
    expect(comment.isOwnedBy(const AppUser(loginName: 'guest')), isFalse);
  });
}
