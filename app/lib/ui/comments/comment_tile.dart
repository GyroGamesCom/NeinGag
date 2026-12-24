import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:neingag/models/models.dart';

import '../comment_media_page.dart';
import '../vote_button.dart';
import '../widgets.dart';
import 'thread_layout.dart';

/// An open comment with its author, body, vote controls and actions.
///
/// Tapping anywhere that is not a link, media, button or avatar folds the
/// comment, and holding it opens the comment menu. All interactions are
/// delegated to callbacks so the owning page keeps the comment state and
/// navigation.
class CommentTile extends StatelessWidget {
  const CommentTile({
    super.key,
    required this.node,
    required this.depth,
    this.answeredHandle,
    required this.onOpenUser,
    required this.onToggle,
    required this.onVote,
    required this.onReply,
    required this.onShowActions,
  });

  final CommentTreeNode node;
  final int depth;

  /// Who this comment answers, when neither the indentation nor the text says
  /// so.
  final String? answeredHandle;

  final ValueChanged<AppUser> onOpenUser;
  final ValueChanged<CommentTreeNode> onToggle;
  final void Function(Comment comment, int score) onVote;
  final ValueChanged<Comment> onReply;
  final ValueChanged<Comment> onShowActions;

  Comment get comment => node.comment;

  @override
  Widget build(BuildContext context) {
    final inline = ThreadLayout.avatarInline(depth);
    // The padding belongs to the avatar's tap target: at 20 pixels the picture
    // alone would be hard to hit next to a body that folds the comment.
    final avatar = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onOpenUser(comment.user),
      child: Padding(
        padding: EdgeInsets.only(
          top: ThreadLayout.rowPadding,
          right: ThreadLayout.avatarGap,
          bottom: inline ? 4 : 8,
        ),
        child: AppAvatar(
          user: comment.user,
          radius: ThreadLayout.avatarRadius(depth),
        ),
      ),
    );
    final header = Padding(
      padding: const EdgeInsets.only(top: ThreadLayout.rowPadding, bottom: 2),
      child: _header(context),
    );
    final content = <Widget>[..._body(context), _actions(context)];

    return Semantics(
      container: true,
      onTapHint: node.awaitsReplies ? 'load replies' : 'collapse',
      onLongPressHint: 'show comment actions',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onToggle(node),
        onLongPress: () {
          HapticFeedback.lightImpact();
          onShowActions(comment);
        },
        child: Padding(
          padding: const EdgeInsets.only(right: ThreadLayout.edge),
          child: inline
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        avatar,
                        Expanded(child: header),
                      ],
                    ),
                    ...content,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatar,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [header, ...content],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    final muted = TextStyle(fontSize: 12, color: outline);
    final answered = answeredHandle;
    return Row(
      children: [
        Flexible(
          child: Text(
            comment.user.handle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const SizedBox(width: 6),
        Text(comment.timeAgo, style: muted),
        if (comment.isDeleted) Text(' · deleted', style: muted),
        if (answered != null) ...[
          const SizedBox(width: 6),
          Icon(Icons.reply, size: 13, color: outline),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              '@$answered',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: muted,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _body(BuildContext context) {
    const style = TextStyle(fontSize: 14, height: 1.35);
    final muted = style.copyWith(color: Theme.of(context).colorScheme.outline);
    if (comment.isDeleted) return [Text('[deleted]', style: muted)];
    // Media-only comments have an empty `text` (the picture lives in the
    // attachments), so they must not fall back to a placeholder.
    final text = comment.text.isNotEmpty ? comment.text : comment.mediaText;
    return [
      if (text.isNotEmpty)
        LinkText(text, style: style)
      else if (!comment.hasMedia)
        Text('[media comment]', style: muted),
      if (comment.hasMedia)
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: CommentMediaThumbnail(comment: comment),
        ),
    ];
  }

  Widget _actions(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // There is nothing left to vote on or answer once a comment is gone.
        if (!comment.isDeleted) ...[
          _voteButton(VoteKind.up, 1, comment.likeCount),
          _voteButton(VoteKind.down, -1, comment.dislikeCount),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(44, _actionHeight),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => onReply(comment),
            child: const Text(
              'Reply',
              softWrap: false,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        IconButton(
          tooltip: 'Comment actions',
          style: IconButton.styleFrom(
            minimumSize: const Size(44, _actionHeight),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          iconSize: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          onPressed: () => onShowActions(comment),
          icon: const Icon(Icons.more_horiz),
        ),
      ],
    );
  }

  static const _actionHeight = 36.0;

  /// A vote pill inside a taller tap target. A near miss would otherwise fold
  /// the comment instead of voting on it.
  Widget _voteButton(VoteKind kind, int score, int count) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {
        HapticFeedback.lightImpact();
        onVote(comment, score);
      },
      child: Padding(
        padding: const EdgeInsets.only(top: 5, bottom: 5, right: 2),
        child: VoteButton(
          kind: kind,
          compact: true,
          thumbs: true,
          active: comment.voteState == score,
          label: count > 0 ? CountText.short(count) : '',
          onTap: () => onVote(comment, score),
        ),
      ),
    );
  }
}
