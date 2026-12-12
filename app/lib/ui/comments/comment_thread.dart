import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import 'comment_tile.dart';

/// A comment together with its (optionally expanded) replies, drawn behind a
/// vertical rail that marks the reply hierarchy.
class CommentThread extends StatelessWidget {
  const CommentThread({
    super.key,
    required this.comment,
    required this.depth,
    required this.hideOffensive,
    this.highlightCommentId,
    this.highlightKey,
    required this.onOpenUser,
    required this.onToggleReplies,
    required this.onVote,
    required this.onReply,
    required this.onLoadReplies,
    required this.onShowActions,
    required this.onRevealOffensive,
  });

  final Comment comment;
  final int depth;
  final bool hideOffensive;
  final String? highlightCommentId;
  final Key? highlightKey;
  final ValueChanged<AppUser> onOpenUser;
  final ValueChanged<Comment> onToggleReplies;
  final void Function(Comment comment, int score) onVote;
  final ValueChanged<Comment> onReply;
  final void Function(Comment comment, bool more) onLoadReplies;
  final ValueChanged<Comment> onShowActions;
  final ValueChanged<Comment> onRevealOffensive;

  @override
  Widget build(BuildContext context) {
    final expanded =
        comment.repliesLoaded &&
        !comment.collapsed &&
        comment.replies.isNotEmpty;
    final highlightKey = comment.id == highlightCommentId
        ? this.highlightKey
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CommentTile(
          comment: comment,
          depth: depth,
          hideOffensive: hideOffensive,
          highlightKey: highlightKey,
          onOpenUser: onOpenUser,
          onToggleReplies: onToggleReplies,
          onVote: onVote,
          onReply: onReply,
          onLoadReplies: onLoadReplies,
          onShowActions: onShowActions,
          onRevealOffensive: onRevealOffensive,
        ),
        if (expanded) _childrenRail(context),
      ],
    );
  }

  /// Draws the replies of [comment] indented behind a vertical rail so the
  /// hierarchy stays readable, with the rail running down next to every reply.
  /// Tapping the rail collapses the thread, so the parent comment itself does
  /// not have to be found and tapped.
  Widget _childrenRail(BuildContext context) {
    final theme = Theme.of(context);
    // Stop deepening the indent on very long threads so the replies keep a
    // usable width; the rail still shows the level.
    final indent = depth < 4 ? 24.0 : 6.0;
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  width: 2,
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final reply in comment.replies)
                  CommentThread(
                    comment: reply,
                    depth: depth + 1,
                    hideOffensive: hideOffensive,
                    highlightCommentId: highlightCommentId,
                    highlightKey: highlightKey,
                    onOpenUser: onOpenUser,
                    onToggleReplies: onToggleReplies,
                    onVote: onVote,
                    onReply: onReply,
                    onLoadReplies: onLoadReplies,
                    onShowActions: onShowActions,
                    onRevealOffensive: onRevealOffensive,
                  ),
              ],
            ),
          ),
          // Invisible hit target over the rail: a tap anywhere along the line
          // collapses the whole thread.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 16,
            child: Semantics(
              button: true,
              label: 'Collapse replies',
              onTap: () => onToggleReplies(comment),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onToggleReplies(comment),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
