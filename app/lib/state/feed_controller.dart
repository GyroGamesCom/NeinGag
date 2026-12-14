import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/log.dart';
import '../core/perceptual_hash.dart';
import '../core/settings.dart';
import '../models/models.dart';
import 'app_state.dart';

typedef PageFetcher = Future<Map<String, dynamic>> Function({
  String? cursor,
  required int count,
});

class FeedController extends ChangeNotifier {
  /// Cached feeds older than this are refreshed in the background on init.
  static const int _cacheMaxAgeMs = 10 * 60 * 1000;

  FeedController({
    required this.app,
    required this.key,
    required this.fetcher,
    this.pageSize = 12,
    this.filterSeen = true,
    this.filterVoted = true,
  }) {
    _blockedTitles = Set.of(app.settings.blockedTitles);
    _blockedInterests = Set.of(app.settings.blockedInterests);
    _blockedTags = Set.of(app.settings.blockedTags);
    _hideReposts = app.settings.hideReposts;
    _repostRetention = app.settings.repostRetention;
    _repostVersion = app.repostVersion;
    app.addListener(_onAppChanged);
  }

  final AppState app;
  final String key;
  final PageFetcher fetcher;
  final int pageSize;

  /// Whether posts already in the local seen cache are hidden. Tag pages keep
  /// every post so browsing a tag never empties the main feed's unseen list.
  final bool filterSeen;

  /// Whether posts the user has upvoted or downvoted are hidden. Main feed
  /// tabs hide them; tag pages still show them.
  final bool filterVoted;

  final List<Post> posts = [];
  String? cursor;
  bool loading = false;
  bool loadingMore = false;
  bool didEnd = false;
  bool initialized = false;
  String? error;
  double savedOffset = 0;

  Set<String> _seen = {};
  Set<int> _fingerprints = {};
  Set<String> _blocked = {};
  Set<String> _blockedTitles = {};
  Set<String> _blockedInterests = {};
  Set<String> _blockedTags = {};
  Set<String> _voted = {};
  int _postVoteVersion = 0;
  bool _hideReposts = true;
  RepostRetention _repostRetention = RepostRetention.days90;
  int _repostVersion = 0;
  int _repostSyncToken = 0;

  bool get _repostFilterActive =>
      filterSeen && app.settings.hideReposts && !app.settings.showSeen;

  Future<void> _loadFingerprints() async {
    final cutoff =
        DateTime.now().millisecondsSinceEpoch -
        app.settings.repostRetention.days * Duration.millisecondsPerDay;
    await app.db.pruneSeenFingerprints(before: cutoff);
    _fingerprints = await app.db.seenFingerprints(since: cutoff);
  }

  bool _isSeenFingerprint(int hash) {
    for (final seenHash in _fingerprints) {
      if (isRepostFingerprint(hash, seenHash)) return true;
    }
    return false;
  }

  /// Removes candidates whose thumbnail matches a remembered seen thumbnail.
  /// Failures to fingerprint a post are ignored (fail open) so a flaky image
  /// CDN can never empty the feed.
  Future<List<Post>> _filterReposts(List<Post> candidates) async {
    if (candidates.isEmpty || !_repostFilterActive || _fingerprints.isEmpty) {
      return candidates;
    }
    final allowed = await Future.wait(
      candidates.map((post) async {
        final hash = await app.fingerprinter.fingerprint(post);
        return hash == null || !_isSeenFingerprint(hash);
      }),
    );
    if (!_repostFilterActive) return candidates;
    return [
      for (var i = 0; i < candidates.length; i++)
        if (allowed[i]) candidates[i],
    ];
  }

  Future<void> init() async {
    if (initialized) return;
    initialized = true;
    _seen = await app.db.seenIds();
    _blocked = await app.db.blockedUsers();
    _voted = await app.db.votedPostIds();
    _postVoteVersion = app.postVoteVersion;
    _blockedTitles = Set.of(app.settings.blockedTitles);
    _blockedInterests = Set.of(app.settings.blockedInterests);
    _blockedTags = Set.of(app.settings.blockedTags);
    _hideReposts = app.settings.hideReposts;
    _repostRetention = app.settings.repostRetention;
    _repostVersion = app.repostVersion;
    await _loadFingerprints();
    savedOffset = await app.db.loadScroll(key);
    final cache = await app.db.loadFeed(key);
    if (cache != null && cache.posts.isNotEmpty) {
      posts
        ..clear()
        ..addAll(
          cache.posts.where(
            (p) =>
                !_blocked.contains(p.creator?.accountId) &&
                !_isBlocked(p) &&
                !(filterVoted && _isVoted(p)),
          ),
        );
      cursor = cache.after;
      didEnd = cache.didEnd;
      notifyListeners();
      if (DateTime.now().millisecondsSinceEpoch - cache.updatedAt >
          _cacheMaxAgeMs) {
        unawaited(refresh(silent: true));
      }
    } else {
      await refresh();
    }
  }

  /// Removes posts whose content was blocked or that were voted on while the
  /// feed is already on screen, and keeps repost filtering in sync with newly
  /// remembered thumbnails or changed repost settings.
  void _onAppChanged() {
    final nextTitles = app.settings.blockedTitles;
    final nextInterests = app.settings.blockedInterests;
    final nextTags = app.settings.blockedTags;
    final blocksChanged =
        !setEquals(nextTitles, _blockedTitles) ||
        !setEquals(nextInterests, _blockedInterests) ||
        !setEquals(nextTags, _blockedTags);
    final votesChanged = app.postVoteVersion != _postVoteVersion;
    final repostSettingsChanged =
        app.settings.hideReposts != _hideReposts ||
        app.settings.repostRetention != _repostRetention;
    final repostsChanged =
        repostSettingsChanged || app.repostVersion != _repostVersion;
    if (!blocksChanged && !votesChanged && !repostsChanged) return;
    if (votesChanged) {
      _postVoteVersion = app.postVoteVersion;
      unawaited(_reloadVotes());
    }
    if (blocksChanged) {
      _blockedTitles = Set.of(nextTitles);
      _blockedInterests = Set.of(nextInterests);
      _blockedTags = Set.of(nextTags);
      final before = posts.length;
      posts.removeWhere(_isBlocked);
      if (posts.length != before) notifyListeners();
    }
    if (repostsChanged) {
      _hideReposts = app.settings.hideReposts;
      _repostRetention = app.settings.repostRetention;
      _repostVersion = app.repostVersion;
      unawaited(_syncReposts());
    }
  }

  /// Reloads seen ids/fingerprints and drops reposts already in the current
  /// list. This catches a repost that is on the same page as its original:
  /// both passed the fetch-time check, then seeing the original made its
  /// fingerprint available.
  Future<void> _syncReposts() async {
    if (!filterSeen) return;
    final token = ++_repostSyncToken;
    try {
      _seen = await app.db.seenIds();
      await _loadFingerprints();
    } catch (e) {
      logError('repost sync error [$key]: $e');
      return;
    }
    if (token != _repostSyncToken) return;
    if (!_repostFilterActive || _fingerprints.isEmpty) return;
    final candidates = posts.where((p) => !_seen.contains(p.id)).toList();
    if (candidates.isEmpty) return;
    final hashes = await Future.wait(
      candidates.map((p) => app.fingerprinter.fingerprint(p)),
    );
    if (token != _repostSyncToken) return;
    if (!_repostFilterActive) return;
    final dropIds = <String>{};
    for (var i = 0; i < candidates.length; i++) {
      final hash = hashes[i];
      if (hash != null && _isSeenFingerprint(hash)) {
        dropIds.add(candidates[i].id);
      }
    }
    if (dropIds.isEmpty) return;
    final before = posts.length;
    posts.removeWhere((p) => dropIds.contains(p.id));
    if (posts.length == before) return;
    await app.db.saveFeed(key, posts, cursor, didEnd);
    notifyListeners();
  }

  Future<void> _reloadVotes() async {
    final voted = await app.db.votedPostIds();
    _voted = voted;
    if (!filterVoted) return;
    final before = posts.length;
    posts.removeWhere(_isVoted);
    if (posts.length == before) return;
    await app.db.saveFeed(key, posts, cursor, didEnd);
    notifyListeners();
  }

  bool _isVoted(Post p) => p.voteState != 0 || _voted.contains(p.id);

  @override
  void dispose() {
    app.removeListener(_onAppChanged);
    super.dispose();
  }

  bool _isBlocked(Post p) {
    if (p.tags.any((tag) => _blockedTags.contains(tag.trim().toLowerCase()))) {
      return true;
    }
    if (p.interests.any(
      (interest) => _blockedInterests.contains(interest.trim().toLowerCase()),
    )) {
      return true;
    }
    if (_blockedTitles.isNotEmpty) {
      final title = p.title.toLowerCase();
      if (_blockedTitles.any(
        (word) => title.contains(word.trim().toLowerCase()),
      )) {
        return true;
      }
    }
    return false;
  }

  /// Cheap, synchronous checks. Repost matching (which needs the thumbnail)
  /// runs separately in [_filterReposts].
  bool _allowed(Post p) {
    if (_blocked.contains(p.creator?.accountId)) return false;
    if (_isBlocked(p)) return false;
    if (filterSeen && !app.settings.showSeen && _seen.contains(p.id)) {
      return false;
    }
    if (filterVoted && _isVoted(p)) return false;
    return true;
  }

  List<Post> _parse(Map<String, dynamic> data) {
    final raw = data['posts'];
    final list = <Post>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) list.add(Post.fromJson(item.cast<String, dynamic>()));
      }
    }
    return list;
  }

  var jumpToTopToken = 0;

  Future<void> refresh({bool silent = false, bool jumpToTop = false}) async {
    if (jumpToTop) jumpToTopToken++;
    if (loading) {
      // A refresh cannot start while another request is in flight, but a
      // jump-to-top must still take effect.
      if (jumpToTop) notifyListeners();
      return;
    }
    // Keep `loading` true for silent refreshes too: the UI only shows the
    // full-screen spinner when the list is empty, and loadMore() must not run
    // concurrently with a refresh that is replacing posts and the cursor.
    loading = true;
    error = null;
    if (!silent || jumpToTop) notifyListeners();
    try {
      _seen = await app.db.seenIds();
      _blocked = await app.db.blockedUsers();
      _voted = await app.db.votedPostIds();
      _postVoteVersion = app.postVoteVersion;
      _blockedTitles = Set.of(app.settings.blockedTitles);
      _blockedInterests = Set.of(app.settings.blockedInterests);
      _blockedTags = Set.of(app.settings.blockedTags);
      _hideReposts = app.settings.hideReposts;
      _repostRetention = app.settings.repostRetention;
      _repostVersion = app.repostVersion;
      await _loadFingerprints();

      final collected = <Post>[];
      final ids = <String>{};
      String? nextCursor;
      var end = false;
      var rounds = 0;

      do {
        final data = await fetcher(cursor: nextCursor, count: pageSize);
        end = (data['didEndOfList'] as num?)?.toInt() == 1;
        nextCursor = data['after']?.toString();
        final candidates = <Post>[];
        for (final post in _parse(data)) {
          if (ids.add(post.id) && _allowed(post)) candidates.add(post);
        }
        collected.addAll(await _filterReposts(candidates));
        rounds++;
      } while (collected.length < pageSize && !end && rounds < 4);

      posts
        ..clear()
        ..addAll(collected);
      cursor = nextCursor;
      didEnd = end;
      await app.db.saveFeed(key, posts, cursor, didEnd);
    } catch (e) {
      error = e.toString();
      logError('feed error [$key]: $e');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// How many pages a single [loadMore] call may fetch while every page is
  /// filtered out (all posts already seen or from blocked users). Reaching
  /// this cap leaves [didEnd] false so the next scroll keeps paging.
  static const _loadMoreRounds = 4;

  Future<void> loadMore() async {
    if (loadingMore || loading || didEnd) return;
    loadingMore = true;
    notifyListeners();
    try {
      var rounds = 0;
      var added = 0;
      var end = false;
      do {
        final data = await fetcher(cursor: cursor, count: pageSize);
        final fetched = _parse(data);
        final ids = posts.map((p) => p.id).toSet();
        final candidates = <Post>[];
        for (final post in fetched) {
          if (ids.add(post.id) && _allowed(post)) candidates.add(post);
        }
        final allowed = await _filterReposts(candidates);
        for (final post in allowed) {
          posts.add(post);
          added++;
        }
        final next = data['after']?.toString();
        final advanced = next != null && next.isNotEmpty && next != cursor;
        if (advanced) cursor = next;
        rounds++;
        // An empty page really is the end of the list. A page that only held
        // already-seen posts is not: keep asking for the next page instead of
        // stopping the feed early. If the cursor cannot advance there is
        // nothing left to request.
        end =
            (data['didEndOfList'] as num?)?.toInt() == 1 ||
            fetched.isEmpty ||
            !advanced;
      } while (added == 0 && !end && rounds < _loadMoreRounds);

      didEnd = end;
      await app.db.saveFeed(key, posts, cursor, didEnd);
    } catch (e) {
      error = e.toString();
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  Future<void> markSeen(Post post) async {
    if (_seen.contains(post.id)) return;
    _seen.add(post.id);
    await app.recordSeen(post);
  }

  Future<void> saveOffset(double offset) async {
    savedOffset = offset;
    await app.db.saveScroll(key, offset);
  }

  Future<void> vote(Post post, int score) async {
    final previous = post.voteState;
    final previousUp = post.upVotes;
    final previousDown = post.downVotes;
    if (previous == score) {
      post.voteState = 0;
      if (score == 1) post.upVotes--;
      if (score == -1) post.downVotes--;
      score = 0;
    } else {
      if (previous == 1) post.upVotes--;
      if (previous == -1) post.downVotes--;
      post.voteState = score;
      if (score == 1) post.upVotes++;
      if (score == -1) post.downVotes++;
    }
    notifyListeners();
    try {
      await app.api.vote(post.id, score, viewType: 'hot', feedId: post.feedId);
    } catch (e) {
      post.voteState = previous;
      post.upVotes = previousUp;
      post.downVotes = previousDown;
      notifyListeners();
      rethrow;
    }
    await app.recordPostVote(post.id, score);
    if (score == 0) {
      _voted.remove(post.id);
      return;
    }
    _voted.add(post.id);
    if (!filterVoted || !posts.remove(post)) return;
    await app.db.saveFeed(key, posts, cursor, didEnd);
    notifyListeners();
  }

  Future<void> reloadBlocks() async {
    _blocked = await app.db.blockedUsers();
    posts.removeWhere((p) => _blocked.contains(p.creator?.accountId));
    notifyListeners();
  }

  /// Drops a post the user deleted, updating the cached feed immediately so a
  /// relaunch does not bring it back.
  void removePost(String postId) {
    final before = posts.length;
    posts.removeWhere((p) => p.id == postId);
    if (posts.length == before) return;
    unawaited(app.db.saveFeed(key, posts, cursor, didEnd));
    notifyListeners();
  }
}
