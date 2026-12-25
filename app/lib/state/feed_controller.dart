import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:visibility_detector/visibility_detector.dart';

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
    this.repostFilterTimeout = const Duration(seconds: 5),
  }) {
    _blockedTitles = Set.of(app.settings.blockedTitles);
    _blockedInterests = Set.of(app.settings.blockedInterests);
    _blockedTags = Set.of(app.settings.blockedTags);
    _hideReposts = app.settings.hideReposts;
    _hidePolls = app.settings.hidePolls;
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

  /// Whether posts the user has upvoted or downvoted are hidden on the next
  /// refresh or page load. Main feed tabs hide them; tag pages still show them.
  final bool filterVoted;

  /// Upper bound for one page's repost thumbnail checks. If fingerprinting
  /// cannot finish in time the page fails open instead of leaving the list
  /// footer spinning forever.
  final Duration repostFilterTimeout;

  final List<Post> posts = [];

  /// Posts shown in the feed for the current display mode. In images-and-GIFs
  /// only mode the underlying list is kept intact so switching back to
  /// everything is instant without refetching or losing cached posts.
  List<Post> visiblePosts({bool? imagesOnly}) {
    final onlyImages = imagesOnly ?? app.settings.imagesOnlyFeed;
    if (!onlyImages) return posts;
    return [
      for (final post in posts)
        if (post.isImageOrGif) post,
    ];
  }

  String? cursor;
  bool loading = false;
  bool loadingMore = false;
  bool didEnd = false;
  bool initialized = false;
  String? error;

  /// Error from the most recent [loadMore] call, shown in the list footer so a
  /// failed page can be retried without discarding the loaded posts.
  String? loadMoreError;
  double savedOffset = 0;

  /// Whether the active refresh was requested as an explicit jump back to the
  /// top. The UI hides the old (already seen) list behind a spinner while this
  /// refresh is in flight instead of flashing stale posts at the top.
  bool refreshingFromTop = false;

  Set<String> _seen = {};
  Set<int> _fingerprints = {};
  Set<String> _blocked = {};
  Set<String> _blockedTitles = {};
  Set<String> _blockedInterests = {};
  Set<String> _blockedTags = {};
  Set<String> _voted = {};
  int _postVoteVersion = 0;
  bool _hideReposts = true;
  bool _hidePolls = true;
  RepostRetention _repostRetention = RepostRetention.days90;
  int _repostVersion = 0;
  int _repostSyncToken = 0;
  bool _syncingReposts = false;
  bool _syncRepostsAgain = false;
  bool _disposed = false;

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
    try {
      final allowed = await Future.wait(
        candidates.map((post) async {
          final hash =
              app.fingerprinter.cached(post) ??
              await app.fingerprinter.fingerprint(post);
          return hash == null || !_isSeenFingerprint(hash);
        }),
      ).timeout(repostFilterTimeout);
      if (!_repostFilterActive) return candidates;
      return [
        for (var i = 0; i < candidates.length; i++)
          if (allowed[i]) candidates[i],
      ];
    } on TimeoutException catch (e) {
      logError('repost filter timed out [$key]: $e');
      return candidates;
    } catch (e) {
      logError('repost filter error [$key]: $e');
      return candidates;
    }
  }

  Future<void> init() async {
    if (initialized) return;
    initialized = true;
    _seen = await app.seenPostIds();
    _blocked = await app.db.blockedUsers();
    _voted = await app.db.votedPostIds();
    _postVoteVersion = app.postVoteVersion;
    _blockedTitles = Set.of(app.settings.blockedTitles);
    _blockedInterests = Set.of(app.settings.blockedInterests);
    _blockedTags = Set.of(app.settings.blockedTags);
    _hideReposts = app.settings.hideReposts;
    _hidePolls = app.settings.hidePolls;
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
                !(_hidePolls && p.isPoll) &&
                !_isBlocked(p),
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

  /// Removes posts whose content was blocked and keeps vote and repost
  /// filtering in sync with changes made while the feed is already on screen.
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
    final pollsChanged = app.settings.hidePolls != _hidePolls;
    if (!blocksChanged && !votesChanged && !repostsChanged && !pollsChanged) {
      return;
    }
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
    if (pollsChanged) {
      _hidePolls = app.settings.hidePolls;
      if (_hidePolls) {
        final before = posts.length;
        posts.removeWhere((p) => p.isPoll);
        if (posts.length != before) {
          unawaited(app.db.saveFeed(key, posts, cursor, didEnd));
          notifyListeners();
        }
      }
    }
  }

  /// Reloads seen ids/fingerprints and drops reposts already in the current
  /// list. This catches a repost that is on the same page as its original:
  /// both passed the fetch-time check, then seeing the original made its
  /// fingerprint available.
  ///
  /// Runs are coalesced so a burst of newly seen posts cannot pile up
  /// overlapping fingerprint sweeps across all open feed tabs, and thumbnails
  /// are checked in small batches to avoid saturating the image download
  /// queue (which feed pagination also needs).
  Future<void> _syncReposts() async {
    if (_disposed) return;
    if (_syncingReposts) {
      _syncRepostsAgain = true;
      return;
    }
    _syncingReposts = true;
    try {
      do {
        _syncRepostsAgain = false;
        await _syncRepostsOnce();
      } while (_syncRepostsAgain && !_disposed);
    } finally {
      _syncingReposts = false;
    }
  }

  Future<void> _syncRepostsOnce() async {
    if (!filterSeen || _disposed) return;
    final token = ++_repostSyncToken;
    try {
      _seen = await app.seenPostIds();
      await _loadFingerprints();
    } catch (e) {
      logError('repost sync error [$key]: $e');
      return;
    }
    if (_disposed || token != _repostSyncToken) return;
    if (!_repostFilterActive || _fingerprints.isEmpty) return;
    final candidates = posts.where((p) => !_seen.contains(p.id)).toList();
    if (candidates.isEmpty) return;
    final dropIds = <String>{};
    const batchSize = 2;
    for (var i = 0; i < candidates.length; i += batchSize) {
      if (_disposed || token != _repostSyncToken) return;
      final end = i + batchSize < candidates.length
          ? i + batchSize
          : candidates.length;
      final batch = candidates.sublist(i, end);
      final hashes = await Future.wait(
        batch.map((p) async {
          final cached = app.fingerprinter.cached(p);
          return cached ?? await app.fingerprinter.fingerprint(p);
        }),
      );
      if (_disposed || token != _repostSyncToken) return;
      for (var j = 0; j < batch.length; j++) {
        final hash = hashes[j];
        if (hash != null && _isSeenFingerprint(hash)) {
          dropIds.add(batch[j].id);
        }
      }
    }
    if (_disposed || dropIds.isEmpty) return;
    if (!_repostFilterActive) return;
    final before = posts.length;
    posts.removeWhere((p) => dropIds.contains(p.id));
    if (posts.length == before) return;
    await app.db.saveFeed(key, posts, cursor, didEnd);
    if (!_disposed) notifyListeners();
  }

  Future<void> _reloadVotes() async {
    _voted = await app.db.votedPostIds();
  }

  bool _isVoted(Post p) => p.voteState != 0 || _voted.contains(p.id);

  @override
  void dispose() {
    _disposed = true;
    _repostSyncToken++;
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
    if (_hidePolls && p.isPoll) return false;
    if (_isBlocked(p)) return false;
    if (filterSeen &&
        !app.settings.showSeen &&
        (_seen.contains(p.id) || app.isPostSeen(p.id))) {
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
  Future<void>? _activeRefresh;
  int _generation = 0;

  Future<void> refresh({bool silent = false, bool jumpToTop = false}) async {
    if (jumpToTop) {
      jumpToTopToken++;
      refreshingFromTop = true;
    }
    if (loading) {
      // A refresh cannot start while another request is in flight, but a
      // jump-to-top must still take effect.
      if (jumpToTop) notifyListeners();
      return _activeRefresh ?? Future<void>.value();
    }
    // Flush pending visibility callbacks so a card that just crossed the seen
    // threshold is already recorded when we read the seen cache below.
    VisibilityDetectorController.instance.notifyNow();
    // Keep `loading` true for silent refreshes too: the UI only shows the
    // full-screen spinner when the list is empty, and loadMore() must not run
    // concurrently with a refresh that is replacing posts and the cursor.
    loading = true;
    refreshingFromTop = jumpToTop;
    error = null;
    if (!silent || jumpToTop) notifyListeners();
    final refresh = _runRefresh();
    _activeRefresh = refresh;
    return refresh;
  }

  Future<void> _runRefresh() async {
    final generation = ++_generation;
    try {
      _seen = await app.seenPostIds();
      _blocked = await app.db.blockedUsers();
      _voted = await app.db.votedPostIds();
      _postVoteVersion = app.postVoteVersion;
      _blockedTitles = Set.of(app.settings.blockedTitles);
      _blockedInterests = Set.of(app.settings.blockedInterests);
      _blockedTags = Set.of(app.settings.blockedTags);
      _hideReposts = app.settings.hideReposts;
      _hidePolls = app.settings.hidePolls;
      _repostRetention = app.settings.repostRetention;
      _repostVersion = app.repostVersion;
      await _loadFingerprints();
      if (generation != _generation) return;

      final collected = <Post>[];
      final ids = <String>{};
      String? nextCursor;
      var end = false;
      var rounds = 0;

      do {
        final data = await fetcher(cursor: nextCursor, count: pageSize);
        if (generation != _generation) return;
        // The user can keep looking at the old feed while the request is in
        // flight. Reload the filters now so posts seen or voted on in the
        // meantime are not brought back by this refresh.
        _seen = await app.seenPostIds();
        _voted = await app.db.votedPostIds();
        if (generation != _generation) return;
        end = (data['didEndOfList'] as num?)?.toInt() == 1;
        nextCursor = data['after']?.toString();
        final candidates = <Post>[];
        for (final post in _parse(data)) {
          if (ids.add(post.id) && _allowed(post)) candidates.add(post);
        }
        final allowed = await _filterReposts(candidates);
        if (generation != _generation) return;
        // Fingerprinting can await image downloads; re-check before committing.
        _seen = await app.seenPostIds();
        _voted = await app.db.votedPostIds();
        if (generation != _generation) return;
        for (final post in allowed) {
          if (_allowed(post)) collected.add(post);
        }
        rounds++;
      } while (collected.length < pageSize && !end && rounds < 4);

      if (generation != _generation) return;
      posts
        ..clear()
        ..addAll(collected);
      cursor = nextCursor;
      didEnd = end;
      loadMoreError = null;
      await app.db.saveFeed(key, posts, cursor, didEnd);
    } catch (e) {
      if (generation == _generation) {
        error = e.toString();
        logError('feed error [$key]: $e');
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        refreshingFromTop = false;
        _activeRefresh = null;
        notifyListeners();
      }
    }
  }

  /// How many pages a single [loadMore] call may fetch while every page is
  /// filtered out (all posts already seen or from blocked users). Reaching
  /// this cap leaves [didEnd] false so the next scroll keeps paging.
  static const _loadMoreRounds = 4;

  Future<void>? _loadMoreTask;

  /// Loads the next page. A call while one is loading waits for that one.
  Future<void> loadMore() {
    if (loadingMore) return _loadMoreTask ?? Future.value();
    if (loading || didEnd) return Future.value();
    return _loadMoreTask = _loadMore();
  }

  /// Loads until there are more [visiblePosts] and returns all of them. A page
  /// can add none, e.g. one with nothing but videos in images-only mode.
  Future<List<Post>> loadMoreVisible() async {
    final before = visiblePosts().length;
    for (var round = 0; round < _loadMoreRounds; round++) {
      await loadMore();
      if (loading || didEnd || loadMoreError != null) break;
      if (visiblePosts().length > before) break;
    }
    return visiblePosts();
  }

  Future<void> _loadMore() async {
    loadingMore = true;
    loadMoreError = null;
    final generation = _generation;
    notifyListeners();
    try {
      var rounds = 0;
      var added = 0;
      var end = false;
      do {
        final data = await fetcher(cursor: cursor, count: pageSize);
        if (generation != _generation) return;
        _seen = await app.seenPostIds();
        _voted = await app.db.votedPostIds();
        if (generation != _generation) return;
        final fetched = _parse(data);
        final ids = posts.map((p) => p.id).toSet();
        final candidates = <Post>[];
        for (final post in fetched) {
          if (ids.add(post.id) && _allowed(post)) candidates.add(post);
        }
        final allowed = await _filterReposts(candidates);
        if (generation != _generation) return;
        _seen = await app.seenPostIds();
        _voted = await app.db.votedPostIds();
        if (generation != _generation) return;
        for (final post in allowed) {
          if (!_allowed(post)) continue;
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

      if (generation != _generation) return;
      didEnd = end;
      await app.db.saveFeed(key, posts, cursor, didEnd);
    } catch (e) {
      if (generation == _generation) {
        loadMoreError = e.toString();
        logError('load more error [$key]: $e');
      }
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
    } else {
      _voted.add(post.id);
    }
    // Keep the card on screen; the updated vote is persisted so the post is
    // skipped the next time the feed is refreshed.
    await app.db.saveFeed(key, posts, cursor, didEnd);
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
