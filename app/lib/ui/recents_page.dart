import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'post_card.dart';
import 'widgets.dart';

class RecentsPage extends StatefulWidget {
  const RecentsPage({super.key});

  @override
  State<RecentsPage> createState() => _RecentsPageState();
}

class _RecentsPageState extends State<RecentsPage> {
  List<Post> _posts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final posts = await context.read<AppState>().db.recents();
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
      appBar: AppBar(title: const Text('Recents')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _posts.isEmpty
          ? const EmptyState(
              message: 'Posts you scroll past will appear here.',
              icon: Icons.history,
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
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
            ),
    );
  }
}
