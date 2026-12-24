import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/ui/comments/thread_layout.dart';
import 'package:neingag/ui/theme/app_theme.dart';

/// A thread in which every comment answers the one before it.
List<CommentTreeNode> chain(int length) {
  final comments = [
    for (var i = 0; i < length; i++)
      Comment.fromJson({
        'commentId': 'c$i',
        'text': 'comment $i',
        'level': i == 0 ? 1 : 2,
        'parent': i == 0 ? '' : 'c${i - 1}',
        'timestamp': 100 + i,
        'user': {'loginName': 'user$i'},
      }),
  ];
  final root = comments.first..repliesLoaded = true;
  root.replies.addAll(comments.skip(1));
  final nodes = [buildCommentTree(root)];
  while (nodes.last.replies.isNotEmpty) {
    nodes.add(nodes.last.replies.single);
  }
  return nodes;
}

void main() {
  test('indentation grows evenly and stops well before the text does', () {
    const layout = ThreadLayout(360);

    for (var depth = 2; depth <= layout.maxDepth; depth++) {
      expect(
        layout.contentLeft(depth) - layout.contentLeft(depth - 1),
        ThreadLayout.step,
      );
    }
    expect(layout.maxDepth, greaterThanOrEqualTo(5));
    expect(layout.contentLeft(15), layout.contentLeft(layout.maxDepth));
    expect(layout.contentLeft(100), lessThanOrEqualTo(360 * 0.4));
  });

  test('a wider screen indents more levels', () {
    expect(
      const ThreadLayout(800).maxDepth,
      greaterThan(const ThreadLayout(360).maxDepth),
    );
    expect(const ThreadLayout(60).maxDepth, 1);
  });

  test('every ancestor has a guide until the indentation is capped', () {
    const layout = ThreadLayout(360);
    final nodes = chain(16);

    final shallow = nodes.take(3).toList();
    expect(layout.guidesFor(shallow), shallow);

    // The innermost line always belongs to the comment being answered.
    final deep = layout.guidesFor(nodes);
    expect(deep, hasLength(layout.maxDepth));
    expect(deep.first, nodes.first);
    expect(deep.last, nodes.last);
  });

  test('a tap in the gutter reaches the closest guide', () {
    const layout = ThreadLayout(360);
    const lanes = 4;

    for (var lane = 0; lane < lanes; lane++) {
      expect(layout.laneAt(layout.guideX(lane), lanes), lane);
      expect(layout.laneAt(layout.guideX(lane) + 8, lanes), lane);
      expect(layout.laneAt(layout.guideX(lane) - 8, lanes), lane);
    }
    expect(layout.laneAt(0, lanes), 0);
    expect(layout.laneAt(layout.contentLeft(lanes), lanes), lanes - 1);
  });

  test('neighbouring guides differ and stand out from the surface', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final scheme = theme.colorScheme;
      final colors = [
        for (var depth = 0; depth < 8; depth++)
          ThreadLayout.guideColor(scheme, depth),
      ];
      for (var i = 0; i < colors.length; i++) {
        expect(colors[i], isNot(scheme.surface));
        if (i > 0) expect(colors[i], isNot(colors[i - 1]));
      }
    }
  });
}
