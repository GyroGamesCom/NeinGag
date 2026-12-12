import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import 'comment_tile.dart';

/// A comment together with its (optionally expanded) replies. A vertical rail
/// drops from the parent's avatar down along its replies to mark the
/// hierarchy.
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
    final tile = CommentTile(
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
    );
    if (!expanded) return tile;

    // The rail hangs from the centre of this comment's avatar and runs down
    // past all of its replies, so it is clear whose replies they are.
    final avatarRadius = CommentTile.avatarRadius(depth);
    final railX = CommentTile.horizontalPadding + avatarRadius - _railWidth / 2;
    final railTop = CommentTile.verticalPadding + avatarRadius * 2 + 4;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [tile, _replies(railX)],
        ),
        Positioned(
          left: railX,
          top: railTop,
          bottom: 6,
          width: _railWidth,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(_railWidth),
              ),
            ),
          ),
        ),
        // Invisible hit target over the rail: a tap anywhere along the line
        // collapses the whole thread.
        Positioned(
          left: railX + _railWidth / 2 - 10,
          top: railTop,
          bottom: 0,
          width: 20,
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
    );
  }

  static const _railWidth = 2.0;

  /// Left edge of a reply's content, measured from the parent thread's left.
  /// Very deep threads stop indenting further so replies keep a usable width.
  double _replyIndent(double railX) => railX + _railWidth + (depth < 4 ? 8 : 2);

  /// The replies of [comment], indented to the right of the rail.
  Widget _replies(double railX) {
    return Padding(
      padding: EdgeInsets.only(left: _replyIndent(railX)),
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
    );
  }
}
