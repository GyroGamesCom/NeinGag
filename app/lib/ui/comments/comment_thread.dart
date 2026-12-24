import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';

import 'collapsed_comment_row.dart';
import 'comment_highlight.dart';
import 'comment_tile.dart';
import 'load_replies_row.dart';
import 'offensive_comment_tile.dart';
import 'thread_layout.dart';
import 'thread_row.dart';

/// The comments whose folding or unfolding should be animated.
///
/// Every tap creates a new instance. A thread that receives one naming a
/// comment it shows plays the transition; one that receives null drops
/// whatever is still running and shows the final state at once.
class CollapseMotion {
  const CollapseMotion(this.comments);

  final Set<Comment> comments;
}

/// A top-level comment with all of its loaded replies, drawn as one list item.
///
/// The reply tree is flattened into rows instead of nested widgets. A quarrel
/// between two people easily produces a chain of a hundred mentions, and
/// flattening keeps the layout depth the same however long it gets. It also
/// means every row of a thread is laid out together, which is what lets the
/// page know the exact position of a comment that is scrolled out of view.
class CommentThread extends StatefulWidget {
  const CommentThread({
    super.key,
    required this.node,
    required this.hideOffensive,
    this.highlight,
    this.motion,
    required this.onOpenUser,
    required this.onToggle,
    required this.onCollapse,
    required this.onVote,
    required this.onReply,
    required this.onLoadReplies,
    required this.onShowActions,
    required this.onRevealOffensive,
  });

  /// The top-level row of the thread.
  final CommentTreeNode node;
  final bool hideOffensive;
  final CommentHighlight? highlight;
  final CollapseMotion? motion;

  final ValueChanged<AppUser> onOpenUser;

  /// A comment was tapped.
  final ValueChanged<CommentTreeNode> onToggle;

  /// The guide line of a comment was tapped.
  final ValueChanged<CommentTreeNode> onCollapse;
  final void Function(Comment comment, int score) onVote;
  final ValueChanged<Comment> onReply;

  /// The next page of replies of the thread was requested.
  final VoidCallback onLoadReplies;
  final ValueChanged<Comment> onShowActions;
  final ValueChanged<Comment> onRevealOffensive;

  @override
  State<CommentThread> createState() => _CommentThreadState();
}

class _CommentThreadState extends State<CommentThread>
    with SingleTickerProviderStateMixin {
  /// 1 while a branch is open, 0 while it is folded.
  late final AnimationController _expansion;
  late final CurvedAnimation _curve;

  /// The comment whose branch is currently opening or closing.
  Comment? _moving;

  @override
  void initState() {
    super.initState();
    _expansion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _curve = CurvedAnimation(
      parent: _expansion,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(CommentThread oldWidget) {
    super.didUpdateWidget(oldWidget);
    final motion = widget.motion;
    if (identical(motion, oldWidget.motion)) return;
    if (motion == null) {
      _expansion.stop();
      _moving = null;
      return;
    }
    final comment = _firstShown(widget.node, motion.comments);
    if (comment != null) _animate(comment);
  }

  @override
  void dispose() {
    _curve.dispose();
    _expansion.dispose();
    super.dispose();
  }

  /// The first of [comments] that has a row in this thread.
  Comment? _firstShown(CommentTreeNode node, Set<Comment> comments) {
    if (comments.contains(node.comment)) return node.comment;
    if (node.comment.collapsed) return null;
    for (final reply in node.replies) {
      final found = _firstShown(reply, comments);
      if (found != null) return found;
    }
    return null;
  }

  void _animate(Comment comment) {
    // A second tap during the transition turns it around where it is.
    final resuming = identical(_moving, comment);
    _moving = comment;
    final done = comment.collapsed
        ? _expansion.reverse(from: resuming ? null : 1)
        : _expansion.forward(from: resuming ? null : 0);
    done.then((_) {
      if (!mounted || !identical(_moving, comment)) return;
      if (_expansion.isAnimating) return;
      setState(() => _moving = null);
    });
  }

  /// Whether [comment] is replaced by the offensive comment placeholder.
  bool _isMasked(Comment comment, AppUser? me) =>
      widget.hideOffensive &&
      comment.isOffensive &&
      !comment.offensiveRevealed &&
      !comment.isOwnedBy(me);

  @override
  Widget build(BuildContext context) {
    final me = context.read<AppState>().user;
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = ThreadLayout(constraints.maxWidth);
        final rows = <Widget>[];
        _addBranch(rows, widget.node, const [], layout, me);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [...rows, const Divider(height: 1)],
        );
      },
    );
  }

  void _addBranch(
    List<Widget> rows,
    CommentTreeNode node,
    List<CommentTreeNode> ancestors,
    ThreadLayout layout,
    AppUser? me,
  ) {
    final comment = node.comment;
    if (identical(comment, _moving)) {
      final branch = <Widget>[];
      _addOpenBranch(branch, node, ancestors, layout, me);
      rows.add(
        _BranchTransition(
          expansion: _curve,
          collapsing: comment.collapsed,
          branch: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: branch,
          ),
          summary: _summaryRow(node, ancestors, layout, me),
        ),
      );
    } else if (comment.collapsed) {
      rows.add(_keyed(comment, _summaryRow(node, ancestors, layout, me)));
    } else {
      _addOpenBranch(rows, node, ancestors, layout, me);
    }
  }

  void _addOpenBranch(
    List<Widget> rows,
    CommentTreeNode node,
    List<CommentTreeNode> ancestors,
    ThreadLayout layout,
    AppUser? me,
  ) {
    rows.add(_keyed(node.comment, _openRow(node, ancestors, layout, me)));
    final path = [...ancestors, node];
    if (node.repliesLoaded) {
      for (final reply in node.replies) {
        _addBranch(rows, reply, path, layout, me);
      }
    }
    if (node.awaitsReplies || node.canLoadMore) {
      rows.add(
        ThreadRow(
          layout: layout,
          ancestors: path,
          onTapGuide: widget.onCollapse,
          child: LoadRepliesRow(node: node, onLoad: widget.onLoadReplies),
        ),
      );
    }
  }

  /// Wraps a comment's row so the page can find, measure and highlight it. The
  /// key moves along when the comment switches between open and folded.
  Widget _keyed(Comment comment, Widget row) {
    final highlight = widget.highlight;
    return HighlightFlash(
      key: CommentRowKey(comment),
      highlight: identical(highlight?.comment, comment) ? highlight : null,
      child: row,
    );
  }

  Widget _openRow(
    CommentTreeNode node,
    List<CommentTreeNode> ancestors,
    ThreadLayout layout,
    AppUser? me,
  ) {
    final comment = node.comment;
    final depth = ancestors.length;
    final avatarRadius = ThreadLayout.avatarRadius(depth);
    final hasRowsBelow =
        node.awaitsReplies ||
        node.canLoadMore ||
        (node.repliesLoaded && node.replies.isNotEmpty);
    // Without indentation of its own a reply no longer sits visibly under its
    // parent. Most say `@name` themselves; name the parent for the others.
    final answered =
        depth > layout.maxDepth && leadingMentionHandle(comment.text).isEmpty
        ? ancestors.last.comment.user.handle
        : null;
    return ThreadRow(
      layout: layout,
      ancestors: ancestors,
      onTapGuide: widget.onCollapse,
      branchY: ThreadLayout.rowPadding + avatarRadius,
      guideTop: hasRowsBelow
          ? ThreadLayout.rowPadding + avatarRadius * 2 + 4
          : null,
      child: _isMasked(comment, me)
          ? OffensiveCommentTile(
              comment: comment,
              depth: depth,
              onReveal: () => widget.onRevealOffensive(comment),
            )
          : CommentTile(
              node: node,
              depth: depth,
              answeredHandle: answered,
              onOpenUser: widget.onOpenUser,
              onToggle: widget.onToggle,
              onVote: widget.onVote,
              onReply: widget.onReply,
              onShowActions: widget.onShowActions,
            ),
    );
  }

  Widget _summaryRow(
    CommentTreeNode node,
    List<CommentTreeNode> ancestors,
    ThreadLayout layout,
    AppUser? me,
  ) {
    return ThreadRow(
      layout: layout,
      ancestors: ancestors,
      onTapGuide: widget.onCollapse,
      child: CollapsedCommentRow(
        node: node,
        depth: ancestors.length,
        masked: _isMasked(node.comment, me),
        onToggle: widget.onToggle,
        onShowActions: widget.onShowActions,
      ),
    );
  }
}

/// Cross-fades an open [branch] into its one-line [summary] while the height
/// follows. The top edge stays put, so rows above never notice.
class _BranchTransition extends StatelessWidget {
  const _BranchTransition({
    required this.expansion,
    required this.collapsing,
    required this.branch,
    required this.summary,
  });

  final Animation<double> expansion;
  final bool collapsing;
  final Widget branch;
  final Widget summary;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        SizeTransition(
          sizeFactor: expansion,
          alignment: Alignment.topLeft,
          child: FadeTransition(opacity: expansion, child: branch),
        ),
        // Only the side that is arriving reacts to taps.
        IgnorePointer(
          ignoring: !collapsing,
          child: FadeTransition(
            opacity: ReverseAnimation(expansion),
            child: summary,
          ),
        ),
      ],
    );
  }
}
