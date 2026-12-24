import '../../models/models.dart';

/// Index of the next post after [from] that has a picture or video, or null at
/// the end. Text-only posts are skipped so a swipe never lands on blank media.
int? nextMediaPostIndex(List<Post> posts, int from) {
  for (var i = from + 1; i < posts.length; i++) {
    final post = posts[i];
    if (post.hasImage || post.hasVideo) return i;
  }
  return null;
}
