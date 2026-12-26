import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../models/models.dart';
import '../page_routes.dart';
import '../post_card.dart';

/// Scrolls the list a post was opened from along with the viewer on top of it,
/// so going back leads to the post the viewer was left at.
///
/// A list only knows the exact place of the posts it has built, the ones around
/// the screen. A post further away is approached in several jumps, one per
/// frame, while the viewer still hides the list.
class FeedFollower {
  FeedFollower(this._list, this._viewer);

  /// Every jump covers at least a screen, so this gets past any run of posts
  /// without media, which the viewer skips.
  static const _maxJumps = 20;

  final ScrollableState? _list;
  final PostDetailRoute<void> _viewer;
  String? _postId;
  int _jumpsLeft = 0;

  /// Whether the viewer has moved on from the post it was opened with.
  bool get hasMoved => _postId != null;

  /// The card of the post the viewer moved on to, if the list shows it.
  StatefulElement? get card {
    for (final card in _builtCards()) {
      if (_postOf(card).id == _postId) return card;
    }
    return null;
  }

  /// Brings [post] to where the first post is when the list is at its top.
  void follow(Post post) {
    if (_list == null) return;
    final resting = _jumpsLeft == 0;
    _postId = post.id;
    _jumpsLeft = _maxJumps;
    if (!resting) return;
    _viewer.layOutBelow(enabled: true);
    SchedulerBinding.instance.addPostFrameCallback(_approach);
  }

  void _approach(Duration _) {
    final offset = _offsetTowardsPost();
    if (offset != null) {
      final position = _list!.position;
      final target = clampDouble(
        offset,
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((target - position.pixels).abs() >= 0.5 && --_jumpsLeft > 0) {
        position.jumpTo(target);
        SchedulerBinding.instance.addPostFrameCallback(_approach);
        return;
      }
    }
    _jumpsLeft = 0;
    _viewer.layOutBelow(enabled: false);
  }

  /// The scroll offset of the post, or of the built card closest to it. Null
  /// when the list does not have the post, e.g. because its author was blocked
  /// in the meantime.
  double? _offsetTowardsPost() {
    final cards = _builtCards();
    if (cards.isEmpty) return null;
    // Taken from a card because the list may have changed since the viewer was
    // opened.
    final posts = (cards.first.widget as PostCard).siblings ?? const <Post>[];
    final index = posts.indexWhere((post) => post.id == _postId);
    if (index < 0) return null;
    StatefulElement? closest;
    var closestDistance = posts.length;
    for (final card in cards) {
      final distance = (posts.indexOf(_postOf(card)) - index).abs();
      if (distance >= closestDistance) continue;
      closest = card;
      closestDistance = distance;
    }
    return closest == null ? null : _slotOf(closest)?.layoutOffset;
  }

  List<StatefulElement> _builtCards() {
    final cards = <StatefulElement>[];
    void visit(Element element) {
      if (element is! StatefulElement || element.widget is! PostCard) {
        element.visitChildElements(visit);
      } else if (_slotOf(element)?.keptAlive == false) {
        cards.add(element);
      }
    }

    final list = _list;
    if (list != null && list.mounted) list.context.visitChildElements(visit);
    return cards;
  }

  static Post _postOf(StatefulElement card) => (card.widget as PostCard).post;

  /// Where [card] is in its list, not counting the padding above the first one.
  static SliverMultiBoxAdaptorParentData? _slotOf(StatefulElement card) {
    for (var box = card.renderObject; box != null; box = box.parent) {
      final slot = box.parentData;
      if (slot is SliverMultiBoxAdaptorParentData) return slot;
    }
    return null;
  }
}
