import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/viewer/media_posts.dart';
import 'package:neingag/ui/viewer/viewer_stage.dart';

void main() {
  const geometry = StageGeometry(bodyHeight: 800, splitHeight: 300);

  test('the media height runs through all three stages', () {
    expect(geometry.mediaHeight(ViewerStage.media.position), 800);
    expect(geometry.mediaHeight(0.5), 550);
    expect(geometry.mediaHeight(ViewerStage.split.position), 300);
    expect(geometry.mediaHeight(1.5), 150);
    expect(geometry.mediaHeight(ViewerStage.comments.position), 0);
  });

  test('the edge between media and comments stays under the finger', () {
    for (final (position, dy) in [(0.0, -120.0), (1.0, 90.0), (0.9, -200.0)]) {
      final before = geometry.mediaHeight(position);
      final after = geometry.mediaHeight(geometry.dragged(position, dy));
      expect(after - before, closeTo(dy, 0.001));
    }
    expect(geometry.dragged(2, -50), 2);
    expect(geometry.dragged(0, 50), 0);
  });

  test('the split view makes room for the keyboard', () {
    final resting = StageGeometry.fit(bodyHeight: 800, keyboard: 0);
    final typing = StageGeometry.fit(bodyHeight: 500, keyboard: 300);

    expect(resting.splitHeight, closeTo(352, 0.001));
    expect(typing.splitHeight, 120);
  });

  test('a released drag settles by distance or by speed', () {
    ViewerStage settled(ViewerStage from, double position, double velocity) =>
        settledStage(from: from, position: position, velocity: velocity);

    expect(settled(ViewerStage.split, 0.9, 0), ViewerStage.split);
    expect(settled(ViewerStage.split, 0.7, 0), ViewerStage.media);
    expect(settled(ViewerStage.split, 1.3, 0), ViewerStage.comments);

    // A flick needs no distance, and a flick back wins over it.
    expect(settled(ViewerStage.split, 1.6, 1500), ViewerStage.split);
    expect(settled(ViewerStage.comments, 1.95, 1500), ViewerStage.split);
  });

  test('full-screen media skips the split view on the way up', () {
    ViewerStage settled(double position, double velocity) => settledStage(
      from: ViewerStage.media,
      position: position,
      velocity: velocity,
    );

    expect(settled(0.2, 0), ViewerStage.media);
    expect(settled(0.3, 0), ViewerStage.comments);
    expect(settled(1.1, 0), ViewerStage.comments);
    expect(settled(0.05, -1500), ViewerStage.comments);
    expect(settled(0, 1500), ViewerStage.media);
    expect(settled(1.8, 1500), ViewerStage.media);
  });

  test('the next post skips posts without media', () {
    Post photo(String id) => Post.fromJson({
      'id': id,
      'type': 'Photo',
      'images': {
        'image700': {'url': 'https://example.com/$id.jpg'},
      },
    });
    final posts = [
      photo('a'),
      Post.fromJson({'id': 'text', 'type': 'Text'}),
      photo('b'),
    ];

    expect(nextMediaPostIndex(posts, 0), 2);
    expect(nextMediaPostIndex(posts, 2), isNull);
  });
}
