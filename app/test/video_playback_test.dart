import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/ui/media_player.dart';

void main() {
  test('surfaces showing the same video share one live controller', () {
    const url = 'https://example.com/shared-feed-video.mp4';

    final feed = VideoPlayback.attach(url);
    final viewer = VideoPlayback.attach(url);

    expect(identical(feed, viewer), isTrue);
    expect(identical(feed.controller, viewer.controller), isTrue);

    // The viewer closing leaves the feed's controller alive and usable.
    VideoPlayback.detach(viewer);
    final reopened = VideoPlayback.attach(url);
    expect(identical(feed, reopened), isTrue);

    VideoPlayback.detach(reopened);
    VideoPlayback.detach(feed);
  });

  test('different videos get different controllers', () {
    const firstUrl = 'https://example.com/video-one.mp4';
    const secondUrl = 'https://example.com/video-two.mp4';

    final first = VideoPlayback.attach(firstUrl);
    final second = VideoPlayback.attach(secondUrl);

    expect(identical(first, second), isFalse);
    expect(identical(first.controller, second.controller), isFalse);

    VideoPlayback.detach(first);
    VideoPlayback.detach(second);
  });

  test('the last surface to leave disposes the controller', () {
    const url = 'https://example.com/temporary-video.mp4';

    final first = VideoPlayback.attach(url);
    VideoPlayback.detach(first);

    final next = VideoPlayback.attach(url);
    expect(identical(first, next), isFalse);

    VideoPlayback.detach(next);
  });
}
