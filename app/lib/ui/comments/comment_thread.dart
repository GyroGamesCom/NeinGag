import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import 'comment_tile.dart';

/// A comment together with its (optionally expanded) replies. A vertical rail
/// drops from the parent's avatar down along its replies, and each reply joins
/// it with a short horizontal branch to its own avatar.
class CommentThread extends StatelessWidget {
  const CommentThread({
    super.key,
    required this.node,
    required this.depth,
    required this.hideOffensive,
    this.highlightCommentId,
    this.highlightKey,
    this.connectorOverhang,
    required this.onOpenUser,
    required this.onToggleReplies,
    required this.onVote,
    required this.onReply,
    required this.onLoadReplies,
    required this.onShowActions,
    required this.onRevealOffensive,
  });

  final CommentTreeNode node;
  final int depth;
  final bool hideOffensive;
  final String? highlightCommentId;
  final Key? highlightKey;

  /// How far to the left of this row the parent thread's vertical rail sits.
  /// Null for a top-level comment, which has no rail to join.
  final double? connectorOverhang;

  final ValueChanged<AppUser> onOpenUser;
  final ValueChanged<CommentTreeNode> onToggleReplies;
  final void Function(Comment comment, int score) onVote;
  final ValueChanged<Comment> onReply;
  final void Function(CommentTreeNode node, bool more) onLoadReplies;
  final ValueChanged<Comment> onShowActions;
  final ValueChanged<Comment> onRevealOffensive;

  @override
  Widget build(BuildContext context) {
    final comment = node.comment;
    final expanded = node.expanded;
    final highlightKey = comment.id == highlightCommentId
        ? this.highlightKey
        : null;
    final tile = CommentTile(
      node: node,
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

    Widget content = tile;
    if (expanded) {
      // The rail hangs from the centre of this comment's avatar and runs down
      // past all of its replies, so it is clear whose replies they are.
      final avatarRadius = CommentTile.avatarRadius(depth);
      final railX =
          CommentTile.horizontalPadding + avatarRadius - _railWidth / 2;
      final railTop = CommentTile.verticalPadding + avatarRadius * 2 + 4;
      content = Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [tile, _replies(railX)],
          ),
          Positioned(
            // A wider transparent hit area around the thin rail makes it easy
            // to tap the vertical line and collapse this comment's replies.
            left: railX - (_railHitWidth - _railWidth) / 2,
            top: railTop,
            bottom: 6,
            width: _railHitWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onToggleReplies(node),
              child: Center(
                child: SizedBox(
                  width: _railWidth,
                  height: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(_railWidth),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return _withParentConnector(context, content);
  }

  static const _railWidth = 2.0;
  static const _railHitWidth = 20.0;

  /// Draws the branch from the parent thread's vertical rail to this row's
  /// avatar. It lives in this row's coordinate space, so it follows the row
  /// exactly even when earlier siblings have different heights.
  Widget _withParentConnector(BuildContext context, Widget child) {
    final overhang = connectorOverhang;
    if (overhang == null || overhang <= 0) return child;
    final avatarRadius = CommentTile.avatarRadius(depth);
    final centerY = CommentTile.verticalPadding + avatarRadius;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -overhang,
          top: centerY - _railWidth / 2,
          width: overhang + CommentTile.horizontalPadding + avatarRadius,
          height: _railWidth,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(_railWidth),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }

  /// Left edge of a reply's content, measured from the parent thread's left.
  /// Very deep threads stop indenting further so replies keep a usable width.
  double _replyIndent(double railX) => railX + _railWidth + (depth < 4 ? 8 : 2);

  /// The replies of [node], indented to the right of the rail.
  Widget _replies(double railX) {
    final indent = _replyIndent(railX);
    final overhang = indent - railX - _railWidth / 2;
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final reply in node.replies)
            CommentThread(
              node: reply,
              depth: depth + 1,
              hideOffensive: hideOffensive,
              highlightCommentId: highlightCommentId,
              highlightKey: highlightKey,
              connectorOverhang: overhang,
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
