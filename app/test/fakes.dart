import 'package:neingag/core/db.dart';
import 'package:neingag/models/cached_feed.dart';
import 'package:neingag/models/models.dart';

/// In-memory no-op [LocalDb]. Subclass and override only what a test needs.
class FakeLocalDb implements LocalDb {
  @override
  Future<void> addSeen(Post post) async {}

  @override
  Future<Set<String>> seenIds() async => {};

  @override
  Future<List<Post>> recents({int limit = 60}) async => [];

  @override
  Future<void> clearSeen() async {}

  @override
  Future<void> addSeenFingerprint(
    String postId,
    int hash, {
    int? seenAt,
  }) async {}

  @override
  Future<Set<int>> seenFingerprints({int? since}) async => {};

  @override
  Future<void> pruneSeenFingerprints({required int before}) async {}

  @override
  Future<void> saveFeed(
    String key,
    List<Post> posts,
    String? after,
    bool didEnd,
  ) async {}

  @override
  Future<CachedFeed?> loadFeed(String key) async => null;

  @override
  Future<void> saveScroll(String key, double offset) async {}

  @override
  Future<double> loadScroll(String key) async => 0;

  @override
  Future<void> saveLocal(Post post) async {}

  @override
  Future<void> removeLocal(String postId) async {}

  @override
  Future<bool> isLocalSaved(String postId) async => false;

  @override
  Future<List<Post>> localSaved() async => [];

  @override
  Future<void> blockUser(String accountId) async {}

  @override
  Future<Set<String>> blockedUsers() async => {};

  @override
  Future<void> unblockUser(String accountId) async {}

  @override
  Future<void> replaceBlockedUsers(Iterable<String> accountIds) async {}

  @override
  Future<Map<String, int>> commentVotes() async => {};

  @override
  Future<void> setCommentVote(String commentId, int vote) async {}

  @override
  Future<Set<String>> votedPostIds() async => {};

  @override
  Future<void> setPostVote(String postId, int vote) async {}
}
