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
    // A comment with no children URL has no reply page. Subcomments are the
    // usual case: 9GAG only keeps two comment levels and gives them none.
    if (parent.childrenUrl.isEmpty) {
      return const CommentPage(<Comment>[], null);
    }
    final form = _cursorForm(parent.childrenUrl);
    form['count'] = '50';
    form['type'] ??= 'hot';
    final body = await _commentCall('/v2/comment-list.json', form);
    return _parseCommentPage(body);
  }

  /// Loads the page of comments that contains [commentId].
  ///
  /// 9GAG's `anchor` mode is what the original app uses to open a comment
  /// from a notification or a `#cs_comment_id=…` deep link. `level: 1` returns
  /// top-level comments around the anchor; `level: 2` returns the reply thread
  /// around a subcomment.
  Future<CommentPage> anchoredComments(
    Post post,
    String commentId, {
    required int level,
    int count = 50,
  }) async {
    if (commentId.isEmpty) return const CommentPage(<Comment>[], null);
    final body = await _commentCall('/v2/comment-list.json', {
      'appId': ApiBase.commentAppId,
      'url': post.url,
      'count': '$count',
      'type': 'anchor',
      'level': '$level',
      'commentId': commentId,
      'prev': '',
      'next': '',
      'feedId': post.feedId,
    });
    return _parseCommentPage(body);
  }

  /// Uploads an image, GIF or video for a comment or reply.
  ///
  /// The original app posts the file as the multipart part `blob` to
  /// `/v1/media.json`; the response carries the `sourceMeta` JSON and `hash`
  /// that `/v1/comment.json` later accepts as `userMedia` and `hash`.
  Future<CommentMediaUpload> uploadCommentMedia({required File file}) async {
    if (commentAuth.isEmpty) throw ApiException('Log in to attach media');
    final ext = p.extension(file.path).toLowerCase();
    final body = await _multipart(
      'v1/media.json',
      absoluteUrl: 'https://comment.9gag.com/v1/media.json',
      fields: {'auth': commentAuth, 'appId': ApiBase.commentAppId},
      fileField: 'blob',
      file: file,
      filename: ext.isEmpty ? '.jpg' : ext,
      contentType: _commentMediaContentType(ext),
    );
    if (body['status'] != 'OK') {
      throw ApiException(
        body['error']?.toString() ?? 'The media could not be uploaded.',
      );
    }
    final payload = (body['payload'] as Map?)?.cast<String, dynamic>();
    final data = (payload?['data'] as Map?)?.cast<String, dynamic>();
    final rawSourceMeta = data?['sourceMeta'];
    final sourceMeta = rawSourceMeta is String
        ? rawSourceMeta.trim()
        : rawSourceMeta == null
        ? ''
        : jsonEncode(rawSourceMeta);
    final hash = data?['hash']?.toString() ?? '';
    if (sourceMeta.isEmpty || hash.isEmpty) {
      throw ApiException('The media could not be uploaded. Try again.');
    }
    return CommentMediaUpload(sourceMeta: sourceMeta, hash: hash);
  }

  static String _commentMediaContentType(String ext) {
    return switch (ext) {
      '.png' => 'image/png',
      '.gif' => 'image/gif',
      '.webp' => 'image/webp',
      '.heic' => 'image/heic',
      '.heif' => 'image/heif',
      '.mp4' => 'video/mp4',
      '.m4v' => 'video/x-m4v',
      '.mov' => 'video/quicktime',
      '.webm' => 'video/webm',
      '.3gp' => 'video/3gpp',
      _ => 'image/jpeg',
    };
  }

  /// Posts a comment, or a reply when [parent] is a comment id.
  ///
  /// 9GAG keeps threads two levels deep, so a reply to a subcomment is sent
  /// with the subcomment's top-level comment as [parent] and an `@name`
  /// prefix in [text]. [Comment.replyParent] and [Comment.replyText] build
  /// both parts.
  ///
  /// 9GAG returns the created comment under `payload.comment`; it is returned
  /// so callers can show it in place instead of reloading the whole list.
  Future<Comment?> addComment(
    Post post,
    String text, {
    String parent = '',
    bool follow = true,
    CommentMediaUpload? media,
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
      if (media != null) 'userMedia': media.userMedia,
      if (media != null) 'hash': media.hash,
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

  /// Permanently deletes one of the signed-in user's comments or replies.
  ///
  /// The original app sends `DELETE /v1/comment.json/<commentId>` to the
  /// comment service with the comment auth, app id and the post URL in
  /// headers. Replies use the same endpoint as their parent comment.
  Future<void> deleteComment(
    String commentId, {
    required String postUrl,
  }) async {
    if (commentAuth.isEmpty) throw ApiException('Log in to delete comments');
    if (commentId.isEmpty) throw ApiException('Comment unavailable');
    Future<Map<String, dynamic>> send() {
      final request = http.Request(
        'DELETE',
        Uri.parse('https://comment.9gag.com/v1/comment.json/$commentId'),
      );
      request.headers.addAll({
        ..._headers(),
        'auth': commentAuth,
        'appId': ApiBase.commentAppId,
        'url': postUrl,
      });
      return _send(request);
    }

    final body = await _withAuthRetry(send);
    if (body['status'] != 'OK') {
      throw ApiException(
        body['error']?.toString() ?? 'The comment could not be deleted.',
      );
    }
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
