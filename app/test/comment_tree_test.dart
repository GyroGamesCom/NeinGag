import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';

Comment comment(
  String id,
  String author,
  int timestamp, {
  String text = '',
  String parent = '',
  int level = 2,
  int childrenTotal = 0,
  String childrenUrl = '',
}) {
  return Comment.fromJson({
    'commentId': id,
    'parent': parent,
    'text': text,
    'level': level,
    'timestamp': timestamp,
    'childrenTotal': childrenTotal,
    'childrenUrl': childrenUrl,
    'user': {'loginName': author, 'accountId': 'a_$author'},
  });
}

Comment thread(
  String id,
  String author,
  int timestamp, {
  required List<Comment> replies,
  int? childrenTotal,
  String childrenUrl = '',
}) {
  final root = comment(
    id,
    author,
    timestamp,
    text: 'root',
    level: 1,
    childrenTotal: childrenTotal ?? replies.length,
    childrenUrl: childrenUrl,
  );
  root.replies.addAll(replies);
  root.repliesLoaded = true;
  return root;
}

List<String> ids(CommentTreeNode node) => [
  for (final child in node.replies) child.comment.id,
];

void main() {
  test('keeps every reply flat when nesting is off', () {
    final root = thread(
      'root',
      'alice',
      100,
      childrenTotal: 4,
      replies: [
        comment('r1', 'bob', 110, text: 'first'),
        comment('r2', 'carol', 120, text: '@bob second'),
        comment('r3', 'bob', 130, text: '@carol third'),
        comment('r4', 'dave', 140, text: 'plain'),
      ],
    );

    final tree = buildCommentTree(root, nestSubReplies: false);

    expect(ids(tree), ['r1', 'r2', 'r3', 'r4']);
    for (final child in tree.replies) {
      expect(child.replies, isEmpty);
      expect(child.totalReplies, 0);
    }
    expect(tree.totalReplies, 4);
    expect(tree.shownReplies, 4);
  });

  test('nests replies under the user named by the leading mention', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('r1', 'bob', 110, text: 'first'),
        comment('r2', 'carol', 120, text: '@bob second'),
        comment('r3', 'bob', 130, text: '@carol third'),
        comment('r4', 'dave', 140, text: '@nobody hello'),
      ],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['r1', 'r4']);
    final bob = tree.replies.first;
    expect(bob.comment.id, 'r1');
    expect(ids(bob), ['r2']);
    final carol = bob.replies.single;
    expect(carol.comment.id, 'r2');
    expect(ids(carol), ['r3']);

    // Counts include descendants, not only the direct row below.
    expect(bob.totalReplies, 2);
    expect(carol.totalReplies, 1);
    expect(tree.replies.last.totalReplies, 0);
  });

  test('a mention targets the latest earlier comment by that user', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('older', 'alice', 110),
        comment('newer', 'alice', 120),
        comment('answer', 'bob', 130, text: '@alice hello'),
      ],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['older', 'newer']);
    expect(ids(tree.replies.first), isEmpty);
    expect(ids(tree.replies.last), ['answer']);
  });

  test('a later comment by the mentioned user is not a target', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('earlier', 'alice', 110),
        comment('answer', 'bob', 120, text: '@alice hello'),
        comment('later', 'alice', 130),
      ],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['earlier', 'later']);
    expect(ids(tree.replies.first), ['answer']);
    expect(ids(tree.replies.last), isEmpty);
  });

  test('a mention of the top-level author stays at the top level', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [comment('answer', 'bob', 110, text: '@alice hello')],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['answer']);
    expect(tree.replies.single.replies, isEmpty);
  });

  test('an explicit target wins over the mention heuristic', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('older', 'alice', 110),
        comment('newer', 'alice', 120),
        comment('answer', 'bob', 130, text: '@alice hello'),
      ],
    );

    final tree = buildCommentTree(root, replyTargets: {'answer': 'older'});

    expect(ids(tree), ['older', 'newer']);
    expect(ids(tree.replies.first), ['answer']);
    expect(ids(tree.replies.last), isEmpty);
  });

  test('an explicit target wins even without a usable timestamp', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('target', 'alice', 110),
        comment('answer', 'bob', 0, text: '@alice hello'),
      ],
    );

    final tree = buildCommentTree(root, replyTargets: {'answer': 'target'});

    expect(ids(tree), ['target']);
    expect(ids(tree.replies.single), ['answer']);
  });

  test('a real parent id nests a reply without a mention', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('first', 'bob', 110),
        comment('second', 'carol', 120, parent: 'first'),
      ],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['first']);
    expect(ids(tree.replies.single), ['second']);
  });

  test('a parent cycle falls back to the flat level', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('a', 'bob', 110, parent: 'b'),
        comment('b', 'carol', 120, parent: 'a'),
      ],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['a', 'b']);
    expect(tree.replies.every((node) => node.replies.isEmpty), isTrue);
  });

  test('a same-second mention cycle still reaches the top level', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('a', 'bob', 120, text: '@carol hello'),
        comment('b', 'carol', 120, text: '@bob hello'),
      ],
    );

    final tree = buildCommentTree(root);

    expect(ids(tree), ['a']);
    expect(ids(tree.replies.single), ['b']);
  });

  test('reads only a leading mention', () {
    expect(leadingMentionToken('@Bob_99 hello'), '@Bob_99');
    expect(leadingMentionToken('  @bob hi'), '@bob');
    expect(leadingMentionToken('@bob'), '@bob');
    expect(leadingMentionToken('@bob, hi'), '@bob');
    expect(leadingMentionToken('hi @bob'), isNull);
    expect(leadingMentionToken('mail@bob'), isNull);
    expect(leadingMentionHandle('@Bob_99 hello'), 'Bob_99');
  });

  test('the top-level row keeps the unloaded reply count', () {
    final root = thread(
      'root',
      'alice',
      100,
      childrenTotal: 10,
      childrenUrl: 'https://example.com/children',
      replies: [comment('r1', 'bob', 110), comment('r2', 'carol', 120)],
    );

    final tree = buildCommentTree(root);

    expect(tree.totalReplies, 10);
    expect(tree.shownReplies, 2);
    expect(tree.canLoadMore, isTrue);
    expect(tree.moreReplies, 8);
  });

  test('stops offering replies after the last page was loaded', () {
    // 9GAG counts removed replies too, so the total is never reached.
    final root = thread(
      'root',
      'alice',
      100,
      childrenTotal: 10,
      childrenUrl: 'https://example.com/children',
      replies: [comment('r1', 'bob', 110)],
    )..repliesExhausted = true;

    expect(buildCommentTree(root).canLoadMore, isFalse);
  });

  test('a top-level row waits for its replies until they are loaded', () {
    final root = comment('root', 'alice', 100, level: 1, childrenTotal: 3);

    expect(buildCommentTree(root).awaitsReplies, isTrue);

    root.repliesLoaded = true;
    expect(buildCommentTree(root).awaitsReplies, isFalse);
  });

  test('links every row to the one it is drawn under', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('r1', 'bob', 110, text: 'first'),
        comment('r2', 'carol', 120, text: '@bob second'),
        comment('r3', 'dave', 130, text: '@carol third'),
      ],
    );

    final tree = buildCommentTree(root);
    final deepest = tree.find(root.replies.last)!;

    expect(deepest.comment.id, 'r3');
    expect(deepest.parent!.comment.id, 'r2');
    expect(deepest.parent!.parent!.comment.id, 'r1');
    expect(deepest.parent!.parent!.parent, same(tree));
    expect(tree.parent, isNull);
    expect(tree.find(comment('other', 'erin', 140)), isNull);
  });

  test('a cached tree is reused until the thread changes', () {
    final root = thread(
      'root',
      'alice',
      100,
      replies: [
        comment('r1', 'bob', 110),
        comment('r2', 'carol', 120, text: '@bob second'),
      ],
    );
    final cache = CommentTreeCache();

    final tree = cache.treeFor(root);
    root.collapsed = true;
    expect(cache.treeFor(root), same(tree));

    final flat = cache.treeFor(root, nestSubReplies: false);
    expect(ids(flat), ['r1', 'r2']);
    expect(ids(cache.treeFor(root)), ['r1']);

    root.replies.add(comment('r3', 'dave', 130));
    expect(ids(cache.treeFor(root)), ['r1', 'r3']);

    // Replacing a reply keeps the length but not the comment.
    final edited = comment('r4', 'dave', 140, text: '@bob edited');
    root.replies[2] = edited;
    expect(cache.treeFor(root).find(edited), isNotNull);

    root.childrenTotal = 9;
    expect(cache.treeFor(root).totalReplies, 9);
  });
}
