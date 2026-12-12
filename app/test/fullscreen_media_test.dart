import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/fullscreen_media_page.dart';

void main() {
  Post photo(String id) => Post.fromJson({
    'id': id,
    'type': 'Photo',
    'images': {
      'image700': {'url': 'https://example.com/$id.jpg'},
    },
  });

  Post video(String id) => Post.fromJson({
    'id': id,
    'type': 'Animated',
    'images': {
      'image700': {'url': 'https://example.com/$id.jpg'},
      'image700sv': {'url': 'https://example.com/$id.mp4'},
    },
  });

  Post text(String id) => Post.fromJson({'id': id, 'type': 'Text'});

  test('keeps only photo, video and GIF posts in feed order', () {
    final posts = [photo('a'), text('b'), video('c'), text('d')];

    final media = fullscreenMediaPosts(posts);

    expect(media.map((p) => p.id), ['a', 'c']);
  });

  test('finds the next media post, skipping text-only posts', () {
    final posts = [photo('a'), text('b'), video('c'), text('d')];

    expect(nextMediaPostIndex(posts, 0), 2);
    expect(nextMediaPostIndex(posts, 2), isNull);
    expect(nextMediaPostIndex(posts, 3), isNull);
  });
}
