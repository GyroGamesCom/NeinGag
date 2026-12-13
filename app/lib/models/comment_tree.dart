import 'dart:math' as math;

import 'comment.dart';

/// A comment in a rendered thread, together with the replies that should be
/// drawn underneath it.
///
/// 9GAG itself keeps threads two levels deep: answering a subcomment posts
/// another level-2 reply whose text starts with an `@name` mention. This tree
/// is a display-only projection of that flat list, inferred from mentions and
/// the API's `parent` field where it is available. The server data, posting,
/// voting and editing all keep working with the flat [Comment.replies] list.
class CommentTreeNode {
  CommentTreeNode._(this.comment, this.thread);

  final Comment comment;

  /// The top-level comment whose flat reply list backs this node's thread.
  final Comment thread;

  /// Replies drawn directly under this row.
  final List<CommentTreeNode> replies = [];

  /// Replies this row represents, including all descendants and — for the
  /// top-level row — replies 9GAG reports but has not loaded yet.
  int totalReplies = 0;

  /// Replies already represented under this row.
  int shownReplies = 0;

  bool get isRoot => identical(comment, thread);

  /// Whether the row's replies are in memory. Simulated replies already are.
  bool get repliesLoaded => isRoot ? thread.repliesLoaded : true;

  bool get expanded =>
      repliesLoaded && !comment.collapsed && replies.isNotEmpty;

  /// Whether the top-level row can page in more flat replies.
  bool get canLoadMore =>
      isRoot &&
      repliesLoaded &&
      !comment.collapsed &&
      totalReplies > shownReplies &&
      (thread.childrenUrl.isNotEmpty ||
          (thread.childrenNext?.isNotEmpty ?? false));

  /// The number of replies the "view more" button would load.
  int get moreReplies =>
      totalReplies > shownReplies ? totalReplies - shownReplies : 0;
}

/// Builds the rendered tree for [root]'s reply thread.
///
/// When [nestSubReplies] is false, every reply stays a direct child of [root],
/// matching 9GAG's own flat list. When it is true, a reply that starts with
/// `@name` is placed under the latest earlier comment written by that user.
/// [replyTargets] carries exact targets recorded while this session posted a
/// reply, which removes the guesswork for the author's own comments.
CommentTreeNode buildCommentTree(
  Comment root, {
  bool nestSubReplies = true,
  Map<String, String> replyTargets = const {},
}) {
  final rootNode = CommentTreeNode._(root, root);
  final nodes = <String, CommentTreeNode>{
    for (final reply in root.replies) reply.id: CommentTreeNode._(reply, root),
  };
  final byId = <String, Comment>{
    root.id: root,
    for (final reply in root.replies) reply.id: reply,
  };

  final targets = <String, Comment>{};
  if (nestSubReplies) {
    final byHandle = <String, List<Comment>>{};
    for (final reply in root.replies) {
      final handle = _handleOf(reply);
      if (handle.isEmpty) continue;
      (byHandle[handle] ??= []).add(reply);
    }
    for (final reply in root.replies) {
      final target = _replyTarget(reply, root, byId, byHandle, replyTargets);
      if (target != null) targets[reply.id] = target;
    }
  }

  final attached = <CommentTreeNode>{};
  final parentOf = <CommentTreeNode, CommentTreeNode>{};
  for (final reply in root.replies) {
    final node = nodes[reply.id];
    if (node == null || !attached.add(node)) continue;
    final target = targets[reply.id];
    final parent = target == null ? rootNode : nodes[target.id] ?? rootNode;
    parent.replies.add(node);
    parentOf[node] = parent;
  }
  _flattenUnreachable(rootNode, parentOf);

  // The top-level row keeps 9GAG's total so "View N replies" can page in the
  // replies that have not been fetched yet. Simulated children are all in
  // memory, so their counts are the number of rows they contain.
  rootNode.totalReplies = math.max(root.childrenTotal, root.replies.length);
  rootNode.shownReplies = root.replies.length;
  for (final node in nodes.values) {
    if (identical(node, rootNode)) continue;
    node.totalReplies = _countReplies(node);
    node.shownReplies = node.totalReplies;
  }
  return rootNode;
}

/// Picks the comment [reply] answers.
///
/// Exact information wins: a target recorded while posting, then 9GAG's own
/// `parent` when it points at another reply. Otherwise the leading `@name` is
/// matched against the thread's authors and the latest comment before [reply]
/// wins, because that is the one the mention was written against.
Comment? _replyTarget(
  Comment reply,
  Comment root,
  Map<String, Comment> byId,
  Map<String, List<Comment>> byHandle,
  Map<String, String> replyTargets,
) {
  final explicitId = replyTargets[reply.id]?.trim() ?? '';
  if (explicitId.isNotEmpty && explicitId != reply.id) {
    final explicit = byId[explicitId];
    if (explicit != null && !identical(explicit, reply)) return explicit;
  }

  final parentId = reply.parent.trim();
  if (parentId.isNotEmpty && parentId != root.id) {
    final parent = byId[parentId];
    if (parent != null &&
        !identical(parent, reply) &&
        _parentChainReachesRoot(parent, root, byId)) {
      return parent;
    }
  }

  final handle = leadingMentionHandle(reply.text).toLowerCase();
  if (handle.isEmpty) return null;

  Comment? best;
  if (_handleOf(root) == handle) best = root;
  for (final candidate in byHandle[handle] ?? const <Comment>[]) {
    if (identical(candidate, reply) || !_notAfter(candidate, reply)) continue;
    if (best == null || candidate.timestamp >= best.timestamp) {
      best = candidate;
    }
  }
  return best;
}

bool _notAfter(Comment candidate, Comment reply) =>
    candidate.timestamp <= reply.timestamp;

String _handleOf(Comment comment) =>
    comment.user.loginName.trim().toLowerCase();

/// Guards against a malformed `parent` cycle hiding a whole thread.
bool _parentChainReachesRoot(
  Comment start,
  Comment root,
  Map<String, Comment> byId,
) {
  final seen = <String>{};
  Comment? cursor = start;
  while (cursor != null) {
    if (identical(cursor, root) || cursor.id == root.id) return true;
    if (!seen.add(cursor.id)) return false;
    final parentId = cursor.parent.trim();
    if (parentId.isEmpty || parentId == root.id) return true;
    cursor = byId[parentId];
  }
  return true;
}

int _countReplies(CommentTreeNode node) {
  var count = node.replies.length;
  for (final reply in node.replies) {
    count += _countReplies(reply);
  }
  return count;
}

/// Reattaches rows caught in a same-second mention cycle to the top level, so
/// malformed data can never make a reply disappear from the thread.
void _flattenUnreachable(
  CommentTreeNode root,
  Map<CommentTreeNode, CommentTreeNode> parentOf,
) {
  final reachable = <CommentTreeNode>{};
  void mark(CommentTreeNode node) {
    if (!reachable.add(node)) return;
    for (final child in node.replies) {
      mark(child);
    }
  }

  mark(root);
  for (final node in parentOf.keys) {
    if (reachable.contains(node)) continue;
    final parent = parentOf[node];
    parent?.replies.remove(node);
    root.replies.add(node);
    mark(node);
  }
}
