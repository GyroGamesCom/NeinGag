part of 'api.dart';

mixin ApiComments on ApiBase {
  Future<Map<String, dynamic>> _commentCall(
    String path,
    Map<String, dynamic> form, {
    String? cursor,
  }) {
    Future<Map<String, dynamic>> send() {
      final base = Uri.parse('https://comment.9gag.com$path');
      final uri = cursor == null || cursor.isEmpty
          ? base
          : Uri.parse('https://comment.9gag.com$path?$cursor');
      final request = http.Request('POST', uri);
      request.headers.addAll(_headers());
      if (form.isNotEmpty) {
        request.bodyFields = form.map((k, v) => MapEntry(k, '$v'));
      }
      return _send(request);
    }

    return _withAuthRetry(send).then((map) {
      if (map['status'] != 'OK') {
        throw ApiException(
          map['error']?.toString() ?? 'Comment request failed',
        );
      }
      return map;
    });
  }

  Map<String, dynamic> _cursorForm(String cursor) {
    final uri = Uri.parse(
      'https://comment.9gag.com/v2/comment-list.json?$cursor',
    );
    final form = <String, dynamic>{};
    uri.queryParameters.forEach((k, v) => form[k] = v);
    return form;
  }

  CommentPage _parseCommentPage(Map<String, dynamic> body) {
    final payload = (body['payload'] as Map?)?.cast<String, dynamic>() ?? {};
    final raw = payload['comments'];
    final list = <Comment>[];
    if (raw is List) {
      for (final c in raw) {
        if (c is Map) list.add(Comment.fromJson(c.cast<String, dynamic>()));
      }
    }
    return CommentPage(list, payload['next']?.toString());
  }

  Future<CommentPage> comments(Post post, {String? cursor}) async {
    if (cursor != null && cursor.isNotEmpty) {
      final body = await _commentCall(
        '/v2/comment-list.json',
        const {},
        cursor: cursor,
      );
      return _parseCommentPage(body);
    }
    final body = await _commentCall('/v2/comment-list.json', {
      'appId': ApiBase.commentAppId,
      'url': post.url,
      'count': '50',
      'type': 'hot',
      'level': '0',
      'commentId': '',
      'prev': '',
      'next': '',
      'feedId': post.feedId,
    });
    return _parseCommentPage(body);
  }

  /// Loads a flat page of comments for [post]. Used by the profile Comments
  /// tab to find a user's comment text.
  Future<CommentPage> postComments(
    Post post, {
    String type = 'new',
    int count = 100,
    String? cursor,
  }) async {
    if (cursor != null && cursor.isNotEmpty) {
      final body = await _commentCall(
        '/v2/comment-list.json',
        const {},
        cursor: cursor,
      );
      return _parseCommentPage(body);
    }
    final body = await _commentCall('/v2/comment-list.json', {
      'appId': ApiBase.commentAppId,
      'url': post.url,
      'count': '$count',
      'type': type,
      'level': '0',
      'commentId': '',
      'prev': '',
      'next': '',
      'feedId': post.feedId,
    });
    return _parseCommentPage(body);
  }

  /// Loads the direct replies to [comment] (or the next page of them).
  Future<CommentPage> threadComments(
    Post post,
    Comment comment, {
    String type = 'new',
    int count = 50,
    String? cursor,
  }) async {
    if (cursor != null && cursor.isNotEmpty) {
      final body = await _commentCall(
        '/v2/comment-list.json',
        const {},
        cursor: cursor,
      );
      return _parseCommentPage(body);
    }
    final body = await _commentCall('/v2/comment-list.json', {
      'appId': ApiBase.commentAppId,
      'url': post.url,
      'count': '$count',
      'type': type,
      'level': '2',
      'commentId': comment.id,
      'prev': '',
      'next': '',
      'feedId': post.feedId,
    });
    return _parseCommentPage(body);
  }

  Future<CommentPage> replies(Comment parent, {String? cursor}) async {
    if (cursor != null && cursor.isNotEmpty) {
      final body = await _commentCall(
        '/v2/comment-list.json',
        const {},
        cursor: cursor,
      );
      return _parseCommentPage(body);
    }
    final form = _cursorForm(parent.childrenUrl);
    form['count'] = '50';
    form['type'] ??= 'hot';
    final body = await _commentCall('/v2/comment-list.json', form);
    return _parseCommentPage(body);
  }

  /// Posts a comment, or a reply when [parent] is a comment id.
  ///
  /// 9GAG returns the created comment under `payload.comment`; it is returned
  /// so callers can show it in place instead of reloading the whole list.
  Future<Comment?> addComment(
    Post post,
    String text, {
    String parent = '',
    bool follow = true,
  }) async {
    if (commentAuth.isEmpty) throw ApiException('Log in to comment');
    final body = await _commentCall('/v1/comment.json', {
      'auth': commentAuth,
      'appId': ApiBase.commentAppId,
      'url': post.url,
      'text': text,
      'isAnonymous': '',
      'parent': parent,
      'follow': follow ? '1' : '0',
      'replyThreadOnly': '0',
      'feedId': post.feedId,
    });
    final payload = body['payload'];
    if (payload is Map) {
      final comment = payload['comment'];
      if (comment is Map) {
        return Comment.fromJson(comment.cast<String, dynamic>());
      }
    }
    return null;
  }

  Future<void> likeComment(
    String commentId,
    int value, {
    String feedId = '',
  }) async {
    if (commentAuth.isEmpty) throw ApiException('Log in to vote on comments');
    await _commentCall('/v1/like.json', {
      'appId': ApiBase.commentAppId,
      'auth': commentAuth,
      'commentId': commentId,
      'value': '$value',
      if (feedId.isNotEmpty) 'feedId': feedId,
    });
  }

  /// Reports [commentId] to 9GAG's moderation team.
  ///
  /// [reportType] uses the original app's codes: 2 spam, 3 pornography,
  /// 5 hatred/bullying, 6 self-harm, 7 violence/gore, 8 child porn,
  /// 9 illegal activities, 11 impersonation.
  Future<void> reportComment({
    required String commentId,
    required String url,
    required int reportType,
  }) async {
    if (commentAuth.isEmpty) throw ApiException('Log in to report comments');
    await _commentCall('/v1/report.json', {
      'auth': commentAuth,
      'appId': ApiBase.commentAppId,
      'url': url,
      'commentId': commentId,
      'userReportData': jsonEncode({'reportType': reportType}),
    });
  }
}
