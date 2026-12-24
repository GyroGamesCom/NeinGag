import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:neingag/models/models.dart';

import '../widgets.dart';
import 'thread_layout.dart';

/// A folded comment: who wrote it, how it starts and how many replies are
/// folded with it, all on one line. Tapping it opens the branch again.
class CollapsedCommentRow extends StatelessWidget {
  const CollapsedCommentRow({
    super.key,
    required this.node,
    required this.depth,
    required this.masked,
    required this.onToggle,
    required this.onShowActions,
  });

  final CommentTreeNode node;
  final int depth;

  /// Whether the text must stay hidden because of the offensive comments
  /// setting.
  final bool masked;

  final ValueChanged<CommentTreeNode> onToggle;
  final ValueChanged<Comment> onShowActions;

  static const _avatarRadius = 10.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final comment = node.comment;
    final hidden = node.totalReplies;
    return Semantics(
      container: true,
      button: true,
      onTapHint: 'expand',
      onLongPressHint: 'show comment actions',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onToggle(node),
        onLongPress: () {
          HapticFeedback.lightImpact();
          onShowActions(comment);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.only(
              top: 4,
              right: ThreadLayout.edge,
              bottom: 4,
            ),
            child: Row(
              children: [
                SizedBox(
                  // Centred where the open comment's avatar sits, so folding
                  // does not shift the picture sideways.
                  width: ThreadLayout.avatarRadius(depth) * 2,
                  child: Center(
                    child: AppAvatar(user: comment.user, radius: _avatarRadius),
                  ),
                ),
                const SizedBox(width: ThreadLayout.avatarGap),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 13, color: scheme.outline),
                      children: [
                        TextSpan(
                          text: comment.user.handle,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        TextSpan(
                          text: '  ${comment.timeAgo}  ',
                          style: const TextStyle(fontSize: 12),
                        ),
                        TextSpan(text: _preview(comment)),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hidden > 0) ...[
                  const SizedBox(width: 8),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: scheme.surfaceContainerHighest,
                      shape: const StadiumBorder(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: Text(
                        '+${CountText.short(hidden)}',
                        semanticsLabel:
                            '$hidden hidden ${hidden == 1 ? 'reply' : 'replies'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _preview(Comment comment) {
    if (comment.isDeleted) return '[deleted]';
    if (masked) return 'Offensive comment hidden';
    final text = comment.text.isNotEmpty ? comment.text : comment.mediaText;
    final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (line.isNotEmpty) return line;
    if (comment.mediaAnimatedUrl.isNotEmpty) return 'GIF';
    if (comment.hasVideo) return 'Video';
    return comment.hasMedia ? 'Photo' : '[media comment]';
  }
}
