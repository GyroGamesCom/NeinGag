import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/api/api.dart';
import '../core/log.dart';
import '../models/models.dart';

/// Collects a user's actual comment texts by scanning the posts where the
/// public 9GAG API says they commented.
///
/// The API exposes only the list of commented posts, not a direct comment
/// history, so the controller looks through recent top-level comments (and a
/// bounded number of reply threads) for comments authored by [user].
class UserCommentsController extends ChangeNotifier {
  UserCommentsController({required this.api, required this.user});

  final Api api;
  final AppUser user;

  final List<UserComment> comments = [];
  final Set<String> _seenCommentIds = {};

  List<Post> _posts = [];
  bool loading = false;
  bool done = false;
  String? error;
  int scannedPosts = 0;
  int totalPosts = 0;

  int _run = 0;
  int _replyBudget = 36;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _run = -1;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool refresh = false}) async {
    if (loading) return;
    if (refresh) {
      comments.clear();
      _seenCommentIds.clear();
      _posts = [];
      done = false;
      error = null;
      scannedPosts = 0;
      totalPosts = 0;
      _replyBudget = 36;
    }
    final run = ++_run;
    loading = true;
    error = null;
    _notify();

    try {
      if (_posts.isEmpty) {
        final data = await api.userPosts(
          userId: user.userId,
          type: 'comment',
          count: 20,
        );
        final raw = data['posts'];
        final posts = <Post>[];
        if (raw is List) {
          for (final item in raw) {
            if (item is Map) {
              posts.add(Post.fromJson(item.cast<String, dynamic>()));
            }
          }
        }
        _posts = posts;
        totalPosts = posts.length;
      }

      const batchSize = 4;
      for (var i = 0; i < _posts.length; i += batchSize) {
        if (run != _run) return;
        final end = math.min(i + batchSize, _posts.length);
        await Future.wait(_posts.sublist(i, end).map(_scanPost));
        if (run != _run) return;
        scannedPosts = end;
        _notify();
      }
      done = true;
    } catch (e) {
      error = e.toString();
    } finally {
      if (run == _run) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> _scanPost(Post post) async {
    if (_disposed) return;
    try {
      final newest = await api.postComments(post, type: 'new', count: 100);
      if (_collect(newest.comments, post) > 0) return;

      final oldest = await api.postComments(post, type: 'old', count: 100);
      if (_collect(oldest.comments, post) > 0) return;

      if (newest.next != null) {
        final next = await api.postComments(
          post,
          type: 'new',
          count: 100,
          cursor: newest.next,
        );
        if (_collect(next.comments, post) > 0) return;
      }
      if (oldest.next != null) {
        final next = await api.postComments(
          post,
          type: 'old',
          count: 100,
          cursor: oldest.next,
        );
        if (_collect(next.comments, post) > 0) return;
      }

      await _scanReplies(post, newest.comments);
    } catch (e) {
      // One post failing should not stop the rest of the scan.
      logError('Failed to scan post comments: $e');
    }
  }

  Future<void> _scanReplies(Post post, List<Comment> topLevel) async {
    if (_disposed) return;
    final threads = topLevel
        .where((comment) => comment.childrenTotal > 0)
        .take(6)
        .toList();
    for (final thread in threads) {
      if (_disposed || _replyBudget <= 0) return;
      _replyBudget--;
      try {
        final page = await api.threadComments(
          post,
          thread,
          type: 'new',
          count: 50,
        );
        if (_collect(page.comments, post) > 0) return;
        for (final reply
            in page.comments
                .where((comment) => comment.childrenTotal > 0)
                .take(2)) {
          if (_replyBudget <= 0) return;
          _replyBudget--;
          final deeper = await api.threadComments(
            post,
            reply,
            type: 'new',
            count: 50,
          );
          if (_collect(deeper.comments, post) > 0) return;
        }
      } catch (e) {
        // Skip this thread and continue.
        logError('Failed to scan comment replies: $e');
      }
    }
  }

  int _collect(List<Comment> page, Post post) {
    if (_disposed) return 0;
    var added = 0;
    for (final comment in page) {
      if (comment.id.isEmpty || !_isTargetUser(comment.user)) continue;
      if (!_seenCommentIds.add(comment.id)) continue;
      comments.add(UserComment(comment: comment, post: post));
      added++;
    }
    if (added > 0) {
      comments.sort(
        (a, b) => b.comment.timestamp.compareTo(a.comment.timestamp),
      );
    }
    return added;
  }

  bool _isTargetUser(AppUser commentUser) {
    if (user.accountId.isNotEmpty && commentUser.accountId == user.accountId) {
      return true;
    }
    if (user.userId.isNotEmpty && commentUser.userId == user.userId) {
      return true;
    }
    return user.loginName.isNotEmpty && commentUser.loginName == user.loginName;
  }
}
