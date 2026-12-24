import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import 'thread_layout.dart';

/// The row under a top-level comment that fetches its first or next page of
/// replies.
///
/// It keeps its height while loading, so nothing around it moves until the
/// replies are there.
class LoadRepliesRow extends StatelessWidget {
  const LoadRepliesRow({super.key, required this.node, required this.onLoad});

  /// The top-level comment whose replies are missing.
  final CommentTreeNode node;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final loading = node.comment.loadingReplies;
    final more = node.repliesLoaded;
    final count = more ? node.moreReplies : node.totalReplies;
    final noun = count == 1 ? 'reply' : 'replies';
    return InkWell(
      onTap: loading ? null : onLoad,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.only(left: 4, right: ThreadLayout.edge),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 18,
                child: loading
                    ? const Padding(
                        padding: EdgeInsets.all(2),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.expand_more, size: 18, color: accent),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  more ? 'View $count more $noun' : 'View $count $noun',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
