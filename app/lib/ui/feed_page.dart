import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/feed_controller.dart';
import 'bottom_bar.dart';
import 'post_card.dart';
import 'widgets.dart';

class FeedPage extends StatefulWidget {
  const FeedPage({
    super.key,
    required this.controller,
    required this.title,
    this.topClearance = 0,
  });

  final FeedController controller;
  final String title;

  /// Space kept above the first post for the floating app bar. Once the feed
  /// scrolls, the posts move underneath the bar instead of the bar pushing the
  /// list down.
  final double topClearance;

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  /// How far beyond the screen posts are built, in screens, so their pictures
  /// have normally loaded before they scroll into view.
  static const _prefetchScreens = 1.25;

  /// How close to the end of the list, in screens, the next page is requested.
  /// Further than [_prefetchScreens], so new posts can be prefetched as well.
  static const _loadMoreScreens = 2.5;

  /// The same distance in pixels after a page failed to load. Much shorter, so
  /// scrolling without a connection does not keep requesting it.
  static const _retryDistance = 700.0;

  final ScrollController _scroll = ScrollController();
  bool _restored = false;
  bool _autoLoadScheduled = false;
  bool _jumpToTopPending = false;
  bool _jumpToTopScheduled = false;
  int _jumpToTopToken = 0;
  Timer? _saveTimer;

  FeedController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _jumpToTopToken = c.jumpToTopToken;
    c.addListener(_onController);
    _scroll.addListener(_onScroll);
    c.init();
  }

  @override
  void dispose() {
    c.removeListener(_onController);
    _scroll.dispose();
    _saveTimer?.cancel();
    super.dispose();
  }

  void _onController() {
    if (c.jumpToTopToken != _jumpToTopToken) {
      _jumpToTopToken = c.jumpToTopToken;
      _restored = true;
      _jumpToTopPending = true;
      _scheduleJumpToTop();
    }
    if (!_restored && c.posts.isNotEmpty && c.savedOffset > 0) {
      _restored = true;
      _restoreOffset(c.savedOffset);
    }
    if (_jumpToTopPending) _scheduleJumpToTop();
    _scheduleAutoLoadMore();
  }

  /// Returns to where the feed was left.
  ///
  /// The list only estimates its length from the posts it has laid out so far,
  /// so a deep [target] can lie beyond the first estimate. Every jump lays out
  /// more posts and improves it; a few of them are enough to arrive.
  void _restoreOffset(double target, {int jumpsLeft = 5}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _jumpToTopPending) return;
      final position = _scroll.position;
      final before = position.pixels;
      _scroll.jumpTo(math.min(target, position.maxScrollExtent));
      final arrived = position.pixels >= target;
      final stuck = position.pixels <= before;
      if (arrived || stuck || jumpsLeft <= 1) return;
      _restoreOffset(target, jumpsLeft: jumpsLeft - 1);
    });
  }

  void _scheduleJumpToTop() {
    if (!_jumpToTopPending || _jumpToTopScheduled) return;
    _jumpToTopScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _jumpToTopScheduled = false;
      if (!mounted || !_scroll.hasClients) return;
      _jumpToTopPending = false;
      _scroll.jumpTo(0);
    });
  }

  /// Keeps requesting pages while the bottom of the list is in view. The
  /// controller intentionally bounds how many filtered pages one call may
  /// fetch, so when the user is already parked at the bottom (for example
  /// after scrolling past many already-seen posts) nothing else would trigger
  /// the next call and the loader would spin forever.
  void _scheduleAutoLoadMore() {
    if (_autoLoadScheduled) return;
    if (c.loading || c.loadingMore || c.didEnd || c.loadMoreError != null) {
      return;
    }
    _autoLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoLoadScheduled = false;
      if (!mounted) return;
      if (c.loading || c.loadingMore || c.didEnd || c.loadMoreError != null) {
        return;
      }
      if (!_scroll.hasClients) {
        c.loadMore();
        return;
      }
      if (_isNearEnd(_scroll.position)) c.loadMore();
    });
  }

  bool _isNearEnd(ScrollPosition position) {
    final distance = c.loadMoreError == null
        ? position.viewportDimension * _loadMoreScreens
        : _retryDistance;
    return position.extentAfter < distance;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (_isNearEnd(position)) c.loadMore();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      c.saveOffset(position.pixels);
    });
  }

  Widget _loadMoreFooter() {
    if (c.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: TextButton.icon(
            onPressed: c.loadMore,
            icon: const Icon(Icons.refresh),
            label: const Text('Could not load more. Tap to retry'),
          ),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pullToRefresh = context.select<AppState, bool>(
      (app) => app.settings.pullToRefresh,
    );
    final imagesOnly = context.select<AppState, bool>(
      (app) => app.settings.imagesOnlyFeed,
    );
    // The other tabs stay mounted. Only the one on screen reads ahead, so they
    // do not compete with it for bandwidth and memory.
    final tabVisible = Visibility.of(context);
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final posts = c.visiblePosts(imagesOnly: imagesOnly);
        final bottomClearance = FloatingTabBar.overlayHeight(context) + 16;
        final topClearance = widget.topClearance;
        if (c.loading && (posts.isEmpty || c.refreshingFromTop)) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.error != null && posts.isEmpty) {
          return ErrorState(message: c.error!, onRetry: c.refresh);
        }
        if (posts.isEmpty) {
          if (!c.didEnd && c.loadMoreError == null) {
            _scheduleAutoLoadMore();
            return const Center(child: CircularProgressIndicator());
          }
          if (c.loadMoreError != null) {
            return ErrorState(message: c.loadMoreError!, onRetry: c.loadMore);
          }
          final empty = ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 160),
              EmptyState(
                message: imagesOnly
                    ? 'No images or GIFs here.\nTurn off “Images & GIFs only” in the top bar to see everything.'
                    : 'Nothing new here.\nRefresh or enable “Show seen posts” in Settings.',
                icon: imagesOnly
                    ? Icons.image_not_supported_outlined
                    : Icons.done_all,
              ),
            ],
          );
          return pullToRefresh
              ? RefreshIndicator(
                  edgeOffset: topClearance,
                  onRefresh: c.refresh,
                  child: empty,
                )
              : empty;
        }

        _scheduleAutoLoadMore();
        _scheduleJumpToTop();
        final list = ListView.builder(
          controller: _scroll,
          scrollCacheExtent: tabVisible
              ? const ScrollCacheExtent.viewport(_prefetchScreens)
              : null,
          padding: EdgeInsets.only(top: topClearance, bottom: bottomClearance),
          itemCount: posts.length + (c.didEnd ? 0 : 1),
          itemBuilder: (context, index) {
            if (index >= posts.length) {
              return _loadMoreFooter();
            }
            final post = posts[index];
            return PostCard(
              key: ValueKey(post.id),
              post: post,
              siblings: posts,
              loadMoreSiblings: c.loadMoreVisible,
              onVote: c.vote,
              onBlocked: () {
                c.reloadBlocks();
              },
              onDeleted: () => c.removePost(post.id),
              // Browsing images/GIFs-only mode must not consume the posts
              // from the seen history; they stay unseen for the full feed.
              trackSeen: !imagesOnly,
            );
          },
        );
        return pullToRefresh
            ? RefreshIndicator(
                edgeOffset: topClearance,
                onRefresh: c.refresh,
                child: list,
              )
            : list;
      },
    );
  }
}
