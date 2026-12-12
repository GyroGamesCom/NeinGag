import 'models.dart';

class CachedFeed {
  final List<Post> posts;
  final String? after;
  final bool didEnd;
  final int updatedAt;
  CachedFeed({
    required this.posts,
    required this.after,
    required this.didEnd,
    required this.updatedAt,
  });
}
