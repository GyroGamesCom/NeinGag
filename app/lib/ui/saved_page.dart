import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'post_card.dart';
import 'widgets.dart';

class SavedPage extends StatefulWidget {
  const SavedPage({super.key});

  @override
  State<SavedPage> createState() => _SavedPageState();
}

class _SavedPageState extends State<SavedPage> {
  List<Post> _posts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final posts = await context.read<AppState>().db.localSaved();
    if (mounted) {
      setState(() {
        _posts = posts;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _posts.isEmpty
          ? const EmptyState(
              message: 'Posts you save will appear here.',
              icon: Icons.bookmark_border,
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: _posts.length,
              itemBuilder: (context, i) {
                final post = _posts[i];
                return PostCard(
                  post: post,
                  siblings: _posts,
                  trackSeen: false,
                  onDeleted: () => setState(
                    () => _posts.removeWhere((p) => p.id == post.id),
                  ),
                );
              },
            ),
    );
  }
}
