import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import 'comment_tile.dart';

/// A comment together with its (optionally expanded) replies. A vertical rail
/// drops from below the parent's avatar down to the branch of its last reply,
/// and each reply joins it with a short horizontal branch to its own avatar.
class CommentThread extends StatelessWidget {
  const CommentThread({
    super.key,
    required this.node,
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
    required this.onContinueThread,
  });

  /// How many indentation levels a thread draws inline before collapsing the
  /// rest behind a "Continue this thread" link. Keeping this small leaves
  /// enough width for body text on phones.
  static const maxInlineDepth = 2;

  final CommentTreeNode node;
  final int depth;
  final bool hideOffensive;
  final String? highlightCommentId;
  final Key? highlightKey;

  final ValueChanged<AppUser> onOpenUser;
  final ValueChanged<CommentTreeNode> onToggleReplies;
  final void Function(Comment comment, int score) onVote;
  final ValueChanged<Comment> onReply;
  final void Function(CommentTreeNode node, bool more) onLoadReplies;
  final ValueChanged<Comment> onShowActions;
  final ValueChanged<Comment> onRevealOffensive;
  final ValueChanged<CommentTreeNode> onContinueThread;

  @override
  Widget build(BuildContext context) {
    final comment = node.comment;
    final expanded = node.expanded;
    final isCutoff = depth >= maxInlineDepth;
    final highlightKey = comment.id == highlightCommentId
        ? this.highlightKey
        : null;
    final tile = CommentTile(
      node: node,
      depth: depth,
      hideOffensive: hideOffensive,
      highlightKey: highlightKey,
      showReplyControls: !isCutoff,
      onOpenUser: onOpenUser,
      onToggleReplies: onToggleReplies,
      onVote: onVote,
      onReply: onReply,
      onLoadReplies: onLoadReplies,
      onShowActions: onShowActions,
      onRevealOffensive: onRevealOffensive,
    );

    Widget content = tile;
    if (isCutoff) {
      if (node.totalReplies > 0) {
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [tile, _continueRow(context)],
        );
      }
    } else if (expanded) {
      // The rail hangs from below this comment's avatar and runs down to the
      // branch of its last reply, so it never trails past the final reply it
      // connects to.
      final avatarRadius = CommentTile.avatarRadius(depth);
      final railX =
          CommentTile.horizontalPadding + avatarRadius - _railWidth / 2;
      final railTop = CommentTile.verticalPadding + avatarRadius * 2 + 4;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _withRailStub(context, tile, railX, railTop),
          _replies(context, railX),
        ],
      );
    }
    return content;
  }

  static const _railWidth = 2.0;
  static const _railHitWidth = 20.0;
  static const _branchRadius = 8.0;

  /// Draws the part of the rail that sits alongside this comment's own tile,
  /// from below its avatar to the first reply row. Each reply row continues
  /// the rail down to its own branch.
  Widget _withRailStub(
    BuildContext context,
    Widget tile,
    double railX,
    double railTop,
  ) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        tile,
        Positioned(
          // A wider transparent hit area around the thin rail makes it easy
          // to tap the vertical line and collapse this comment's replies.
          left: railX - (_railHitWidth - _railWidth) / 2,
          top: railTop,
          bottom: -1,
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
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(_railWidth / 2),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Opens the deeper replies of a row that reached [maxInlineDepth].
  Widget _continueRow(BuildContext context) {
    final theme = Theme.of(context);
    final left =
        CommentTile.horizontalPadding + CommentTile.avatarRadius(depth) * 2 + 8;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(left: left, bottom: 2),
        child: TextButton(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 30),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => onContinueThread(node),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Flexible(
                child: Text(
                  'Continue this thread',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Left edge of a reply's content, measured from the parent thread's left.
  /// Threads stop nesting inline at [maxInlineDepth], so this only runs for
  /// the top levels.
  double _replyIndent(double railX) => railX + _railWidth + 8;

  /// The replies of [node], indented to the right of the rail.
  Widget _replies(BuildContext context, double railX) {
    final indent = _replyIndent(railX);
    final color = Theme.of(context).colorScheme.outlineVariant;
    final replies = node.replies;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < replies.length; i++)
          _ReplyRow(
            railX: railX,
            indent: indent,
            childDepth: depth + 1,
            isLast: i == replies.length - 1,
            connectorColor: color,
            onTapRail: () => onToggleReplies(node),
            child: CommentThread(
              node: replies[i],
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
              onContinueThread: onContinueThread,
            ),
          ),
      ],
    );
  }
}

/// One reply row inside a thread: the parent thread's rail continues down
/// alongside it (stopping at this row's branch when it is the last reply),
/// curves into the branch to the reply's avatar, and makes the rail tappable.
class _ReplyRow extends StatelessWidget {
  const _ReplyRow({
    required this.railX,
    required this.indent,
    required this.childDepth,
    required this.isLast,
    required this.connectorColor,
    required this.onTapRail,
    required this.child,
  });

  /// Left edge of the parent thread's rail in this row's coordinates.
  final double railX;

  /// Left edge of the reply's content in this row's coordinates.
  final double indent;

  final int childDepth;
  final bool isLast;
  final Color connectorColor;
  final VoidCallback onTapRail;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final avatarRadius = CommentTile.avatarRadius(childDepth);
    final centerY = CommentTile.verticalPadding + avatarRadius;
    final branchEndX = indent + CommentTile.horizontalPadding + avatarRadius;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _ReplyConnectorPainter(
                color: connectorColor,
                railX: railX,
                branchEndX: branchEndX,
                centerY: centerY,
                isLast: isLast,
                radius: CommentThread._branchRadius,
                strokeWidth: CommentThread._railWidth,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: indent),
          child: child,
        ),
        Positioned(
          // A wider transparent hit area around the thin rail makes it easy
          // to tap the vertical line and collapse the parent's replies.
          left:
              railX -
              (CommentThread._railHitWidth - CommentThread._railWidth) / 2,
          top: 0,
          bottom: isLast ? null : 0,
          height: isLast ? centerY : null,
          width: CommentThread._railHitWidth,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTapRail,
          ),
        ),
      ],
    );
  }
}

/// Paints the parent thread's rail through one reply row and the curved branch
/// into the reply's avatar. On the last reply the rail ends at the branch
/// instead of continuing down past the row.
class _ReplyConnectorPainter extends CustomPainter {
  const _ReplyConnectorPainter({
    required this.color,
    required this.railX,
    required this.branchEndX,
    required this.centerY,
    required this.isLast,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;

  /// Left edge of the rail in this row's coordinates.
  final double railX;

  final double branchEndX;
  final double centerY;
  final bool isLast;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final axisX = railX + strokeWidth / 2;
    final curveStartY = math.max(0.0, centerY - radius);
    final path = Path()..moveTo(axisX, 0);
    if (isLast) {
      path.lineTo(axisX, curveStartY);
    } else {
      path.lineTo(axisX, size.height);
      path.moveTo(axisX, curveStartY);
    }
    path
      ..quadraticBezierTo(axisX, centerY, axisX + radius, centerY)
      ..lineTo(branchEndX, centerY);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ReplyConnectorPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.railX != railX ||
      oldDelegate.branchEndX != branchEndX ||
      oldDelegate.centerY != centerY ||
      oldDelegate.isLast != isLast ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth;
}
