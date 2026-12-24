import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import '../widgets.dart';
import 'thread_layout.dart';

/// Placeholder for a comment 9GAG marked as offensive while the account's
/// Hide offensive comments setting is on. Tapping reveals that one comment
/// for the current session.
class OffensiveCommentTile extends StatelessWidget {
  const OffensiveCommentTile({
    super.key,
    required this.comment,
    required this.depth,
    required this.onReveal,
  });

  final Comment comment;
  final int depth;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(fontSize: 12, color: theme.colorScheme.outline);
    return InkWell(
      onTap: onReveal,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          0,
          ThreadLayout.rowPadding,
          ThreadLayout.edge,
          ThreadLayout.rowPadding + 4,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppAvatar(
              user: comment.user,
              radius: ThreadLayout.avatarRadius(depth),
            ),
            const SizedBox(width: ThreadLayout.avatarGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          comment.user.handle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(comment.timeAgo, style: muted),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.visibility_off_outlined,
                        size: 14,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Offensive comment hidden',
                          style: muted.copyWith(fontSize: 13),
                        ),
                      ),
                      Text(
                        'Show',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
