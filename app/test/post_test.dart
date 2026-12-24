import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';

void main() {
  test('parses post tags and interests', () {
    final post = Post.fromJson({
      'id': 'a9qVmyj',
      'title': 'A post',
      'url': 'https://9gag.com/gag/a9qVmyj',
      'tags': [
        {'key': 'funny', 'url': '/funny'},
        {'key': 'relationship', 'url': '/relationship'},
      ],
      'interests': ['relationship', 'memes'],
    });

    expect(post.tags, ['funny', 'relationship']);
    expect(post.interests, ['relationship', 'memes']);
  });

  test('serialises the current vote state', () {
    final post = Post.fromJson({
      'id': 'abc',
      'title': 'A post',
      'url': 'https://9gag.com/gag/abc',
      'isVoted': 0,
      'upVoteCount': 2,
      'downVoteCount': 1,
    });
    post
      ..voteState = 1
      ..upVotes = 3;

    final restored = Post.fromJson(post.toJson());

    expect(restored.voteState, 1);
    expect(restored.upVotes, 3);
    expect(restored.downVotes, 1);
  });

  test('parses nested polling data even when the post type is Photo', () {
    final post = Post.fromJson({
      'id': 'aQgqMGz',
      'type': 'Photo',
      'url': 'https://9gag.com/gag/aQgqMGz',
      'title': '',
      'polling': {
        'type': 'simple',
        'options': [
          {'type': 'text', 'display': '1'},
          {'type': 'text', 'display': '2'},
        ],
        'duration': 172800,
        'metrics': {
          'entry_id': 'aQgqMGz',
          'options': [
            {'type': 'text', 'display': '1'},
            {'type': 'text', 'display': '2'},
          ],
          'counts': [14900, 48700],
          'total_votes': 63600,
          'user_voted_option': null,
          'is_active': false,
          'duration': 172800,
          'created_at': 1797083566,
          'ends_at': 1797256366,
        },
      },
    });

    expect(post.isPoll, isTrue);
    final poll = post.poll!;
    expect(poll.totalVotes, 63600);
    expect(poll.hasVoted, isFalse);
    expect(poll.isActive, isFalse);
    expect(poll.isEnded, isTrue);
    expect(poll.options.map((o) => o.text), ['1', '2']);
    expect(poll.options.map((o) => o.votes), [14900, 48700]);
    expect(poll.options.first.percentage, closeTo(23.427, 0.01));
    expect(poll.totalDuration, const Duration(days: 2));
  });

  test('parses flat poll results with a user vote', () {
    final post = Post.fromJson({
      'id': 'abc',
      'type': 'Photo',
      'polling': {
        'entry_id': 'abc',
        'options': [
          {'index': 0, 'text': '1', 'votes': 3, 'percentage': 75.0},
          {'index': 1, 'text': '2', 'votes': 1, 'percentage': 25.0},
        ],
        'total_votes': 4,
        'user_voted_option': 1,
        'duration': 3600,
        'created_at': 100,
        'ends_at': 3700,
      },
    });

    expect(post.isPoll, isTrue);
    final poll = post.poll!;
    expect(poll.options[0].percentage, 75.0);
    expect(poll.options[1].isUserChoice, isTrue);
    expect(poll.selectedOptionPosition, 1);
    expect(poll.winningOptionPosition, 0);
  });

  test('applies an optimistic poll vote and round-trips through toJson', () {
    final post = Post.fromJson({
      'id': 'abc',
      'type': 'Photo',
      'polling': {
        'type': 'simple',
        'options': [
          {'type': 'text', 'display': '1'},
          {'type': 'text', 'display': '2'},
        ],
        'metrics': {
          'options': [
            {'type': 'text', 'display': '1'},
            {'type': 'text', 'display': '2'},
          ],
          'counts': [1, 2],
          'total_votes': 3,
          'user_voted_option': null,
          'is_active': true,
          'created_at': 100,
          'ends_at': 3700,
        },
      },
    });

    final voted = post.poll!.withVoteAt(1);
    post.updatePoll(voted);
    expect(voted.hasVoted, isTrue);
    expect(voted.totalVotes, 4);
    expect(voted.options[0].votes, 1);
    expect(voted.options[1].votes, 3);
    expect(voted.options[0].percentage, 25.0);
    expect(voted.options[1].percentage, 75.0);
    expect(voted.selectedOptionPosition, 1);

    final restored = Post.fromJson(post.toJson());
    expect(restored.poll!.hasVoted, isTrue);
    expect(restored.poll!.totalVotes, 4);
    expect(restored.poll!.options.map((o) => o.votes), [1, 3]);
    expect(restored.poll!.selectedOptionPosition, 1);
  });

  test('regular photo posts are not treated as polls', () {
    final post = Post.fromJson({
      'id': 'plain',
      'type': 'Photo',
      'title': 'A post',
      'url': 'https://9gag.com/gag/plain',
    });
    expect(post.isPoll, isFalse);
    expect(post.poll, isNull);
  });

  test('classifies photos and GIFs for images-only feed mode', () {
    Post parse(Map<String, dynamic> extra) =>
        Post.fromJson({'id': 'x', 'url': 'https://9gag.com/gag/x', ...extra});

    final photo = parse({
      'type': 'Photo',
      'images': {
        'image700': {'url': 'https://example.com/photo.jpg'},
      },
    });
    final gif = parse({
      'type': 'Animated',
      'images': {
        'image700': {'url': 'https://example.com/gif.jpg'},
        'image700sv': {'url': 'https://example.com/gif.mp4', 'hasAudio': 0},
      },
    });
    final animatedVideo = parse({
      'type': 'Animated',
      'images': {
        'image700': {'url': 'https://example.com/clip.jpg'},
        'image460sv': {'url': 'https://example.com/clip.mp4', 'hasAudio': 1},
      },
    });
    final video = parse({
      'type': 'Video',
      'images': {
        'image700': {'url': 'https://example.com/video.jpg'},
      },
      'video': {'videoUrl': 'https://example.com/video.mp4'},
    });
    final text = parse({'type': 'Text'});

    expect(photo.isImageOrGif, isTrue);
    expect(photo.isGif, isFalse);
    expect(photo.isVideo, isFalse);
    expect(gif.isImageOrGif, isTrue);
    expect(gif.isGif, isTrue);
    expect(gif.isVideo, isFalse);
    expect(animatedVideo.isImageOrGif, isFalse);
    expect(animatedVideo.isGif, isFalse);
    expect(animatedVideo.isVideo, isTrue);
    expect(video.isImageOrGif, isFalse);
    expect(video.isGif, isFalse);
    expect(video.isVideo, isTrue);
    expect(text.isImageOrGif, isFalse);
  });

  group('aspect ratios', () {
    Post parse(Map<String, dynamic> images) => Post.fromJson({
      'id': 'x',
      'url': 'https://9gag.com/gag/x',
      'images': images,
    });

    test('come from the image variant that is shown', () {
      final post = parse({
        'image700': {
          'url': 'https://example.com/700.jpg',
          'width': 700,
          'height': 1400,
        },
        'image460': {
          'url': 'https://example.com/460.jpg',
          'width': 460,
          'height': 460,
        },
      });
      expect(post.imageUrl, 'https://example.com/700.jpg');
      expect(post.imageAspectRatio, 0.5);
      expect(post.videoAspectRatio, isNull);

      final small = parse({
        'image460': {
          'url': 'https://example.com/460.jpg',
          'width': 460,
          'height': 230,
        },
      });
      expect(small.imageUrl, 'https://example.com/460.jpg');
      expect(small.imageAspectRatio, 2);
    });

    test('are null when the metadata is missing or absurd', () {
      expect(parse({}).imageAspectRatio, isNull);
      for (final size in [
        <String, dynamic>{},
        {'width': 700},
        {'width': 700, 'height': 0},
        {'width': '700', 'height': '400'},
        {'width': 1, 'height': 4000},
        {'width': 4000, 'height': 1},
      ]) {
        final post = parse({
          'image700': {'url': 'https://example.com/a.jpg', ...size},
          'image700sv': {'url': 'https://example.com/a.mp4', ...size},
        });
        expect(post.imageAspectRatio, isNull, reason: '$size');
        expect(post.videoAspectRatio, isNull, reason: '$size');
      }
    });

    test('keep the shape of long posts', () {
      final post = parse({
        'image700': {
          'url': 'https://example.com/long.jpg',
          'width': 700,
          'height': 10000,
        },
      });
      expect(post.imageAspectRatio, closeTo(0.07, 0.001));
    });
  });

  test('recognises posts written by the signed-in account', () {
    final post = Post.fromJson({
      'id': 'abc',
      'title': 'Mine',
      'url': 'https://9gag.com/gag/abc',
      'creator': {'userId': 'u_1', 'accountId': 'a_1', 'displayName': 'tester'},
    });

    expect(post.isOwnedBy(const AppUser(userId: 'u_1')), isTrue);
    expect(post.isOwnedBy(const AppUser(accountId: 'a_1')), isTrue);
    expect(post.isOwnedBy(const AppUser(accountId: 'a_2')), isFalse);
    expect(post.isOwnedBy(null), isFalse);
    expect(post.isOwnedBy(const AppUser(loginName: 'guest')), isFalse);
  });
}
