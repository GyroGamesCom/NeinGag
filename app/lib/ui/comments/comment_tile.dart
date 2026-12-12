import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:provider/provider.dart';

import '../comment_media_page.dart';
import '../vote_button.dart';
import '../widgets.dart';
import 'offensive_comment_tile.dart';

/// A single comment row with its author, body, vote controls and actions.
///
/// All interactions are delegated to callbacks so the owning page keeps the
/// comment state and navigation.
class CommentTile extends StatelessWidget {
  const CommentTile({
    super.key,
    required this.comment,
    required this.depth,
    required this.hideOffensive,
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
  final Key? highlightKey;
  final ValueChanged<AppUser> onOpenUser;
  final ValueChanged<Comment> onToggleReplies;
  final void Function(Comment comment, int score) onVote;
  final ValueChanged<Comment> onReply;
  final void Function(Comment comment, bool more) onLoadReplies;
  final ValueChanged<Comment> onShowActions;
  final ValueChanged<Comment> onRevealOffensive;

  /// Layout metrics shared with [CommentThread], which lines its reply rail
  /// up with the centre of the avatar.
  static const horizontalPadding = 12.0;
  static const verticalPadding = 6.0;
  static double avatarRadius(int depth) => depth == 0 ? 15 : 12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = context.read<AppState>().user;
    final isMine =
        me != null &&
        ((comment.user.userId.isNotEmpty && comment.user.userId == me.userId) ||
            (comment.user.accountId.isNotEmpty &&
                comment.user.accountId == me.accountId));
    if (hideOffensive &&
        comment.isOffensive &&
        !comment.offensiveRevealed &&
        !isMine) {
      return OffensiveCommentTile(
        comment: comment,
        depth: depth,
        onReveal: () => onRevealOffensive(comment),
      );
    }
    final expanded = comment.repliesLoaded && !comment.collapsed;
    final replyWord = comment.childrenTotal == 1 ? 'reply' : 'replies';
    // Media-only comments have an empty `text` (the picture lives in the
    // attachments), so they must not fall back to "[deleted]".
    final bodyText = comment.text.isNotEmpty
        ? comment.text
        : comment.mediaText.isNotEmpty
        ? comment.mediaText
        : '';
    return Container(
      key: highlightKey,
      padding: const EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      color: highlightKey == null
          ? null
          : theme.colorScheme.primaryContainer.withValues(alpha: 0.28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => onOpenUser(comment.user),
            customBorder: const CircleBorder(),
            child: AppAvatar(user: comment.user, radius: avatarRadius(depth)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              // Tapping a comment with replies loads them (first time) or
              // expands/collapses the already loaded subcomments. Buttons and
              // links inside the comment keep their own tap behaviour.
              onTap: comment.childrenTotal > 0
                  ? () => onToggleReplies(comment)
                  : null,
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: InkWell(
                          onTap: () => onOpenUser(comment.user),
                          borderRadius: BorderRadius.circular(6),
                          child: Text(
                            comment.user.handle,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: depth == 0 ? 12 : 11,
                            ),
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
                      if (comment.isDeleted)
                        const Text(
                          ' · deleted',
                          style: TextStyle(fontSize: 10),
                        ),
                      if (comment.childrenTotal > 0) ...[
                        const Spacer(),
                        Icon(
                          expanded ? Icons.expand_less : Icons.expand_more,
                          size: 16,
                          color: theme.colorScheme.outline,
                        ),
                      ],
                    ],
                  ),
                  if (bodyText.isNotEmpty)
                    LinkText(
                      bodyText,
                      style: TextStyle(
                        fontSize: depth == 0 ? 14 : 13,
                        height: 1.3,
                      ),
                    )
                  else if (comment.isDeleted)
                    LinkText(
                      '[deleted]',
                      style: TextStyle(
                        fontSize: depth == 0 ? 14 : 13,
                        height: 1.3,
                        color: theme.colorScheme.outline,
                      ),
                    )
                  else if (!comment.hasMedia)
                    Text(
                      '[media comment]',
                      style: TextStyle(
                        fontSize: depth == 0 ? 14 : 13,
                        height: 1.3,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  if (comment.hasMedia)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: CommentMediaThumbnail(comment: comment),
                    ),
                  const SizedBox(height: 2),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      VoteButton(
                        kind: VoteKind.up,
                        compact: true,
                        thumbs: true,
                        active: comment.voteState == 1,
                        label: comment.likeCount > 0
                            ? CountText.short(comment.likeCount)
                            : '',
                        onTap: () => onVote(comment, 1),
                      ),
                      const SizedBox(width: 2),
                      VoteButton(
                        kind: VoteKind.down,
                        compact: true,
                        thumbs: true,
                        active: comment.voteState == -1,
                        label: comment.dislikeCount > 0
                            ? CountText.short(comment.dislikeCount)
                            : '',
                        onTap: () => onVote(comment, -1),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 26),
                        ),
                        onPressed: () => onReply(comment),
                        child: const Text(
                          'Reply',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      if (comment.childrenTotal > 0)
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 26),
                          ),
                          onPressed: comment.loadingReplies
                              ? null
                              : () => onToggleReplies(comment),
                          child: comment.loadingReplies
                              ? const SizedBox(
                                  height: 14,
                                  width: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  !comment.repliesLoaded
                                      ? 'View ${comment.childrenTotal} $replyWord'
                                      : expanded
                                      ? 'Hide $replyWord'
                                      : 'Show ${comment.childrenTotal} $replyWord',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: comment.loadingReplies
                                        ? theme.colorScheme.outline
                                        : theme.colorScheme.primary,
                                  ),
                                ),
                        ),
                      Tooltip(
                        message: 'Comment actions',
                        child: TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 26),
                          ),
                          onPressed: () => onShowActions(comment),
                          child: Icon(
                            Icons.more_horiz,
                            size: 17,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (comment.repliesLoaded &&
                      !comment.collapsed &&
                      comment.childrenTotal > comment.replies.length &&
                      (comment.childrenUrl.isNotEmpty ||
                          (comment.childrenNext?.isNotEmpty ?? false)))
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 28),
                        ),
                        onPressed: () => onLoadReplies(comment, true),
                        child: Text(
                          'View ${comment.childrenTotal - comment.replies.length} more replies',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
