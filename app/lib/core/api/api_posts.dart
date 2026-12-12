part of 'api.dart';

mixin ApiPosts on ApiBase {
  /// Upload quota for the signed-in account (`GET /v2/post-quota`).
  Future<UploadQuota> uploadQuota() async {
    final data = await _get('post-quota');
    return UploadQuota(
      quota: (data['quota'] as num?)?.toInt() ?? 0,
      limit: (data['limit'] as num?)?.toInt() ?? 0,
      wait: (data['wait'] as num?)?.toInt() ?? 0,
      cooldown: (data['cooldown'] as num?)?.toInt() ?? 0,
    );
  }

  /// First `post-submit` step: streams the selected photo/video as
  /// `imageData` and returns the server's media/meta status.
  Future<Map<String, dynamic>> uploadPostMedia({
    required String uploadId,
    required File file,
    required String filename,
    required String contentType,
  }) {
    Future<Map<String, dynamic>> send() => _multipart(
      'post-submit',
      fields: {'step': 'imageData', 'uploadId': uploadId},
      fileField: 'imageData',
      file: file,
      filename: filename,
      contentType: contentType,
    );
    return _withAuthRetry(send);
  }

  /// Second `post-submit` step: title, tags and the NSFW/anonymous flags.
  Future<Map<String, dynamic>> submitPostMetadata({
    required String uploadId,
    required String title,
    required List<String> tags,
    required bool nsfw,
    required bool anonymous,
  }) {
    return _post('post-submit', {
      'step': 'metaData',
      'uploadId': uploadId,
      'moderate': '1',
      'title': title,
      'isNSFW': nsfw ? '1' : '0',
      'isAnonymous': anonymous ? '1' : '0',
      'tags': tags.join(','),
      'fbCreateAction': '0',
    });
  }

  /// Final `post-submit` step. The response contains `post` once the server
  /// has finished creating it; callers can repeat this step while it is still
  /// being processed.
  Future<Map<String, dynamic>> triggerPostCreation(String uploadId) {
    return _post('post-submit', {
      'step': 'triggerCreation',
      'uploadId': uploadId,
      'moderate': '1',
    });
  }

  Future<void> vote(
    String postId,
    int score, {
    String viewType = 'hot',
    String feedId = '',
  }) async {
    await _post('vote', {
      'entryIds': postId,
      'scores': score,
      'views': viewType,
      if (feedId.isNotEmpty) 'feedIds': feedId,
    });
  }

  Future<void> savePost(String postId, bool save, {String feedId = ''}) async {
    if (save) {
      await _post('post-save', {'id': postId, 'feedId': feedId});
    } else {
      await _delete('post-save', {'id': postId, 'feedId': feedId});
    }
  }

  /// Permanently deletes one of the signed-in user's posts.
  ///
  /// The original app issues `DELETE /v2/post?entryId=<post id>` through the
  /// same signed API client as the other post calls.
  Future<void> deletePost(String postId) async {
    if (postId.isEmpty) throw ApiException('Post unavailable');
    await _delete('post', {'entryId': postId});
  }

  Future<void> blockUser(String accountId) async {
    await _post('user-block/accountId/$accountId', {});
  }

  /// Follows (`follow: true`) or unfollows a comment thread.
  ///
  /// 9GAG serves this on the regular API host, not the comment host, and
  /// returns `{followed: 0|1}` in its `data` payload. The server state is
  /// returned so callers can reflect it even if the request was idempotent.
  Future<bool> followThread(String threadId, {required bool follow}) async {
    if (threadId.isEmpty) throw ApiException('Thread unavailable');
    final data = await _post('follow-thread', {
      'threadId': threadId,
      'follow': follow ? 1 : 0,
    });
    final followed = (data['followed'] as num?)?.toInt();
    return followed == null ? follow : followed == 1;
  }

  /// Reads the current follow state of [threadId].
  Future<bool> isFollowingThread(String threadId) async {
    if (threadId.isEmpty) return false;
    final data = await _get('follow-thread', query: {'threadId': threadId});
    return (data['followed'] as num?)?.toInt() == 1;
  }
}
