import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final max = _scroll.position.maxScrollExtent;
        _scroll.jumpTo(math.min(c.savedOffset, max));
      });
    }
    if (_jumpToTopPending) _scheduleJumpToTop();
    _scheduleAutoLoadMore();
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
      final position = _scroll.position;
      if (position.pixels > position.maxScrollExtent - 700) {
        c.loadMore();
      }
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels > position.maxScrollExtent - 700) {
      c.loadMore();
    }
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
