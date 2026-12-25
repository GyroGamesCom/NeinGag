import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';
import '../state/app_state.dart';
import '../state/feed_controller.dart';
import 'post_card.dart';
import 'widgets.dart';

/// A full-screen feed containing only posts that carry a single tag.
class TagFeedPage extends StatelessWidget {
  const TagFeedPage({super.key, required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('#$tag', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          TagMenuButton(
            tag: tag,
            onBlocked: () {
              final navigator = Navigator.of(context);
              if (navigator.canPop()) navigator.pop();
            },
          ),
        ],
      ),
      body: TagFeedView(tag: tag),
    );
  }
}

/// Three-dot tag menu with Block/Unblock actions. Reused by the tag page and
/// the Interests screen so both tag details offer the same controls.
class TagMenuButton extends StatelessWidget {
  const TagMenuButton({
    super.key,
    required this.tag,
    this.interest,
    this.onBlocked,
  });

  final String tag;

  /// When set, the menu also offers blocking the whole interest.
  final String? interest;
  final VoidCallback? onBlocked;

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && context.mounted;
  }

  Future<void> _block(BuildContext context) async {
    if (!await _confirm(
      context,
      title: 'Block #$tag?',
      message: 'Posts tagged with it will be hidden from your feeds and search results. You can unblock the tag later in Settings > Contents you see > Blocked tags.',
      action: 'Block',
    )) {
      return;
    }
    if (!context.mounted) return;

    final app = context.read<AppState>();
    await app.blockTag(tag);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Tag #$tag blocked')));
    onBlocked?.call();
  }

  Future<void> _unblock(BuildContext context) async {
    final app = context.read<AppState>();
    await app.unblockTag(tag);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Tag #$tag unblocked')));
  }

  Future<void> _blockInterest(BuildContext context, String value) async {
    if (!await _confirm(
      context,
      title: 'Block interest $value?',
      message: 'Posts from this interest will be hidden from your feeds. You can unblock the interest later in Settings > Contents you see > Blocked interests.',
      action: 'Block',
    )) {
      return;
    }
    if (!context.mounted) return;

    final app = context.read<AppState>();
    await app.blockInterest(value);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Interest $value blocked')));
    onBlocked?.call();
  }

  Future<void> _unblockInterest(BuildContext context, String value) async {
    final app = context.read<AppState>();
    await app.unblockInterest(value);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Interest $value unblocked')));
  }

  @override
  Widget build(BuildContext context) {
    final blocked = context.select<AppState, bool>(
      (app) => app.settings.isTagBlocked(tag),
    );
    final blockedInterest = interest == null
        ? false
        : context.select<AppState, bool>(
            (app) => app.settings.isInterestBlocked(interest!),
          );
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      tooltip: interest == null ? 'Tag options' : 'Tag and interest options',
      onSelected: (value) {
        if (value == 'block') {
          _block(context);
        } else if (value == 'unblock') {
          _unblock(context);
        } else if (value == 'block-interest' && interest != null) {
          _blockInterest(context, interest!);
        } else if (value == 'unblock-interest' && interest != null) {
          _unblockInterest(context, interest!);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: blocked ? 'unblock' : 'block',
          child: Row(
            children: [
              Icon(blocked ? Icons.lock_open_outlined : Icons.block, size: 18),
              const SizedBox(width: 10),
              Text(blocked ? 'Unblock tag' : 'Block tag'),
            ],
          ),
        ),
        if (interest != null)
          PopupMenuItem(
            value: blockedInterest ? 'unblock-interest' : 'block-interest',
            child: Row(
              children: [
                Icon(
                  blockedInterest ? Icons.lock_open_outlined : Icons.interests,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Text(blockedInterest ? 'Unblock interest' : 'Block interest'),
              ],
            ),
          ),
      ],
    );
  }
}

/// Paginated list of posts for a tag. Uses the same feed controller as the
/// main tabs so refresh, load-more and blocked-tag filtering behave
/// consistently.
class TagFeedView extends StatefulWidget {
  const TagFeedView({super.key, required this.tag, this.bottomPadding = 24});

  final String tag;
  final double bottomPadding;

  @override
  State<TagFeedView> createState() => _TagFeedViewState();
}

class _TagFeedViewState extends State<TagFeedView> {
  static const _pageSize = 20;

  late final AppState _app;
  late final FeedController _controller;
  final ScrollController _scroll = ScrollController();
  bool _tagBlocked = false;
  bool _autoLoadScheduled = false;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _tagBlocked = _app.settings.isTagBlocked(widget.tag);
    _app.addListener(_onAppChanged);
    _controller = FeedController(
      app: _app,
      key: 'tag:${SettingsStore.normalizeTag(widget.tag)}',
      pageSize: _pageSize,
      filterSeen: false,
      filterVoted: false,
      fetcher: _fetchPage,
    );
    _scroll.addListener(_onScroll);
    _controller.addListener(_scheduleAutoLoadMore);
    _controller.init();
  }

  @override
  void dispose() {
    _app.removeListener(_onAppChanged);
    _controller.removeListener(_scheduleAutoLoadMore);
    _scroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleAutoLoadMore() {
    if (_autoLoadScheduled || !mounted) return;
    final c = _controller;
    if (c.loading || c.loadingMore || c.didEnd || c.loadMoreError != null) {
      return;
    }
    _autoLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoLoadScheduled = false;
      if (!mounted) return;
      final c = _controller;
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

  Widget _loadMoreFooter() {
    if (_controller.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: TextButton.icon(
            onPressed: _controller.loadMore,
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

  void _onAppChanged() {
    final blocked = _app.settings.isTagBlocked(widget.tag);
    if (blocked == _tagBlocked) return;
    _tagBlocked = blocked;
    if (mounted) setState(() {});
    // The controller dropped the posts while the tag was blocked; fetch them
    // again as soon as the tag is unblocked.
    if (!blocked) _controller.refresh();
  }

  Future<Map<String, dynamic>> _fetchPage({
    String? cursor,
    required int count,
  }) async {
    final fromIndex = int.tryParse(cursor ?? '') ?? 0;
    final data = await _app.api.tagPosts(
      widget.tag,
      fromIndex: fromIndex,
      count: count,
    );
    // tag-search paginates with a numeric fromIndex and does not return a
    // cursor, so expose the next offset through the feed controller's cursor.
    data['after'] = '${fromIndex + count}';
    final raw = data['posts'];
    if (raw is! List || raw.isEmpty) data['didEndOfList'] = 1;
    return data;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels > position.maxScrollExtent - 700) {
      _controller.loadMore();
    }
  }

  Future<void> _unblock() async {
    await _app.unblockTag(widget.tag);
    if (!mounted) return;
    await _controller.refresh();
  }

  Widget _blockedState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.block, size: 48),
            const SizedBox(height: 12),
            Text('You blocked #${widget.tag}.', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: _unblock,
              child: const Text('Unblock tag'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_tagBlocked) return _blockedState();
    final pullToRefresh = context.select<AppState, bool>(
      (app) => app.settings.pullToRefresh,
    );
    final imagesOnly = context.select<AppState, bool>(
      (app) => app.settings.imagesOnlyFeed,
    );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final posts = _controller.visiblePosts(imagesOnly: imagesOnly);
        if (_controller.loading && posts.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_controller.error != null && posts.isEmpty) {
          return ErrorState(
            message: _controller.error!,
            onRetry: _controller.refresh,
          );
        }
        if (posts.isEmpty) {
          if (!_controller.didEnd && _controller.loadMoreError == null) {
            _scheduleAutoLoadMore();
            return const Center(child: CircularProgressIndicator());
          }
          if (_controller.loadMoreError != null) {
            return ErrorState(
              message: _controller.loadMoreError!,
              onRetry: _controller.loadMore,
            );
          }
          return EmptyState(
            message: imagesOnly
                ? 'No images or GIFs for #${widget.tag}.'
                : 'No posts for #${widget.tag}.',
            icon: imagesOnly ? Icons.image_not_supported_outlined : Icons.tag,
          );
        }

        _scheduleAutoLoadMore();
        final list = ListView.builder(
          controller: _scroll,
          padding: EdgeInsets.only(bottom: widget.bottomPadding),
          itemCount: posts.length + (_controller.didEnd ? 0 : 1),
          itemBuilder: (context, index) {
            if (index >= posts.length) {
              return _loadMoreFooter();
            }
            final post = posts[index];
            return PostCard(
              key: ValueKey(post.id),
              post: post,
              siblings: posts,
              loadMoreSiblings: _controller.loadMoreVisible,
              onVote: _controller.vote,
              onBlocked: _controller.reloadBlocks,
              onDeleted: () => _controller.removePost(post.id),
              trackSeen: false,
            );
          },
        );
        return pullToRefresh
            ? RefreshIndicator(onRefresh: _controller.refresh, child: list)
            : list;
      },
    );
  }
}
