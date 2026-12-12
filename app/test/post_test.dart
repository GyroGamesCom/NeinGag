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
}
