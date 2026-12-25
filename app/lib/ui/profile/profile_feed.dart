import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/log.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../post_card.dart';
import '../widgets.dart';

/// Paged list of a user's posts for one profile tab (`upload`, `upvote` or
/// `saved`).
class ProfileFeed extends StatefulWidget {
  const ProfileFeed({super.key, required this.userId, required this.type});

  final String userId;
  final String type;

  @override
  State<ProfileFeed> createState() => _ProfileFeedState();
}

class _ProfileFeedState extends State<ProfileFeed>
    with AutomaticKeepAliveClientMixin {
  static const _pageSize = 20;

  final List<Post> _posts = [];
  final ScrollController _scroll = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  bool _didEnd = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void didUpdateWidget(ProfileFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.userId != oldWidget.userId) {
      _posts.clear();
      _didEnd = false;
      _error = null;
      _loading = true;
      _load();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  List<Post> _parse(Map<String, dynamic> data) {
    final raw = data['posts'];
    final hidePolls = context.read<AppState>().settings.hidePolls;
    final posts = <Post>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final post = Post.fromJson(item.cast<String, dynamic>());
          if (hidePolls && post.isPoll) continue;
          posts.add(post);
        }
      }
    }
    return posts;
  }

  int _rawCount(Map<String, dynamic> data) {
    final raw = data['posts'];
    return raw is List ? raw.length : 0;
  }

  bool _endOfList(Map<String, dynamic> data, int count) {
    final value = data['didEndOfList'];
    return value == true || value == 1 || value == '1' || count < _pageSize;
  }

  Future<void> _load() async {
    if (widget.userId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<AppState>().api.userPosts(
        userId: widget.userId,
        type: widget.type,
      );
      final posts = _parse(data);
      if (mounted) {
        setState(() {
          _posts
            ..clear()
            ..addAll(posts);
          _didEnd = _endOfList(data, _rawCount(data));
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _didEnd || _posts.isEmpty) return;
    _loadingMore = true;
    if (mounted) setState(() {});
    try {
      final data = await context.read<AppState>().api.userPosts(
        userId: widget.userId,
        type: widget.type,
        olderThan: _posts.last.id,
      );
      final posts = _parse(data);
      if (mounted) {
        setState(() {
          _posts.addAll(posts);
          _didEnd = _endOfList(data, _rawCount(data));
        });
      }
    } catch (e) {
      logError('Failed to load profile feed: $e');
      if (mounted) setState(() => _didEnd = true);
    } finally {
      _loadingMore = false;
      if (mounted) setState(() {});
    }
  }

  String get _emptyMessage {
    switch (widget.type) {
      case 'upvote':
        return 'No upvotes yet.';
      case 'saved':
        return 'Nothing saved yet.';
      default:
        return 'No posts yet.';
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);
    if (_posts.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 60),
          EmptyState(message: _emptyMessage, icon: Icons.inbox_outlined),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _posts.length + (_didEnd ? 0 : 1),
        itemBuilder: (context, i) {
          if (i >= _posts.length) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final post = _posts[i];
          return PostCard(
            post: post,
            siblings: _posts,
            loadMoreSiblings: () async {
              await _loadMore();
              return _posts;
            },
            trackSeen: false,
            onDeleted: () =>
                setState(() => _posts.removeWhere((p) => p.id == post.id)),
          );
        },
      ),
    );
  }
}
