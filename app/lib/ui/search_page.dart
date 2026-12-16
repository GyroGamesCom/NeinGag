import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'post_card.dart';
import 'widgets.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  List<Post> _posts = [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _searched = true;
    });
    try {
      final app = context.read<AppState>();
      final data = await app.api.searchPosts(query);
      final raw = data['posts'];
      final posts = <Post>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) {
            final post = Post.fromJson(item.cast<String, dynamic>());
            if ((app.settings.hidePolls && post.isPoll) ||
                app.settings.isPostBlocked(
                  title: post.title,
                  tags: post.tags,
                  interests: post.interests,
                )) {
              continue;
            }
            posts.add(post);
          }
        }
      }
      if (mounted) setState(() => _posts = posts);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: const InputDecoration(
            hintText: 'Search NeinGag…',
            border: InputBorder.none,
          ),
        ),
        actions: [
          IconButton(onPressed: _search, icon: const Icon(Icons.search)),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(message: _error!, onRetry: _search);
    if (!_searched) {
      return const EmptyState(
        message: 'Search posts by keyword or tag.',
        icon: Icons.search,
      );
    }
    if (_posts.isEmpty) {
      return const EmptyState(message: 'No results.', icon: Icons.search_off);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _posts.length,
      itemBuilder: (context, i) {
        final post = _posts[i];
        return PostCard(
          post: post,
          siblings: _posts,
          trackSeen: false,
          onDeleted: () =>
              setState(() => _posts.removeWhere((p) => p.id == post.id)),
        );
      },
    );
  }
}
