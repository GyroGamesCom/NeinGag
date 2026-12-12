import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import '../widgets.dart';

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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onReveal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppAvatar(user: comment.user, radius: depth == 0 ? 15 : 12),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          comment.user.handle,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: depth == 0 ? 12 : 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        comment.timeAgo,
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.colorScheme.outline,
                        ),
                      ),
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
                          style: TextStyle(
                            fontSize: depth == 0 ? 13 : 12,
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
                      Text(
                        'Show',
                        style: TextStyle(
                          fontSize: 12,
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
