part of 'api.dart';

mixin ApiFeeds on ApiBase {
  /// Home feed (`feed-list`). This endpoint only honours `fresh` as a type;
  /// the ranked categories (hot/top/trending) are served by [postList].
  Future<Map<String, dynamic>> feed({
    String? type,
    int count = 12,
    String? after,
  }) {
    return _get(
      'feed-list',
      query: {
        if (type != null && type.isNotEmpty) 'type': type,
        'itemCount': count,
        'entryTypes': ApiBase.entryTypes,
        if (after != null && after.isNotEmpty) 'after': after,
      },
    );
  }

  /// Ranked category feeds (`post-list`). Unlike `feed-list`, this endpoint
  /// honours `type` (hot/top/trending/fresh) and paginates with
  /// `olderThan=<id of the last post>`.
  ///
  /// The response has no `after` cursor, so one is synthesised from the last
  /// post to keep the same cursor handling as `feed-list`.
  Future<Map<String, dynamic>> postList({
    required String type,
    int count = 12,
    String? olderThan,
  }) async {
    final data = await _get(
      'post-list',
      query: {
        'type': type,
        'itemCount': count,
        'entryTypes': ApiBase.entryTypes,
        if (olderThan != null && olderThan.isNotEmpty) 'olderThan': olderThan,
      },
    );
    if ((data['after']?.toString() ?? '').isEmpty) {
      final raw = data['posts'];
      if (raw is List && raw.isNotEmpty) {
        final last = raw.last;
        if (last is Map && last['id'] != null) {
          data['after'] = last['id'].toString();
        }
      }
    }
    return data;
  }

  /// [type] is one of `upload`, `upvote`, `comment` or `saved`.
  /// `comment` lists the posts the user commented on (as in 9GAG's profile
  /// Comments tab), not the comment bodies themselves.
  Future<Map<String, dynamic>> userPosts({
    required String userId,
    required String type,
    int count = 20,
    String? olderThan,
  }) {
    return _get(
      'post-list',
      query: {
        'userId': userId,
        'type': type,
        'itemCount': count,
        'entryTypes': ApiBase.entryTypes,
        if (olderThan != null && olderThan.isNotEmpty) 'olderThan': olderThan,
      },
    );
  }

  Future<Map<String, dynamic>> searchPosts(
    String query, {
    int fromIndex = 0,
    int count = 20,
  }) {
    return _get(
      'search',
      query: {
        'query': query,
        'fromIndex': fromIndex,
        'itemCount': count,
        'entryTypes': ApiBase.entryTypes,
        'sortBy': '',
      },
    );
  }

  Future<Map<String, dynamic>> tagPosts(
    String tag, {
    int fromIndex = 0,
    int count = 20,
  }) {
    return _get(
      'tag-search',
      query: {
        'query': tag,
        'fromIndex': fromIndex,
        'itemCount': count,
        'entryTypes': ApiBase.entryTypes,
        'sortBy': '',
      },
    );
  }
}
