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
