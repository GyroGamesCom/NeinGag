import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/models.dart';
import 'api/api.dart';
import 'api/api_exception.dart';

/// Which server-side step of the upload pipeline is currently running.
enum PostUploadStage { media, details, creation }

class PostUploadStatus {
  const PostUploadStatus(this.stage, this.message);

  final PostUploadStage stage;
  final String message;
}

/// Everything needed to publish a photo, GIF or video post.
class PostDraft {
  const PostDraft({
    required this.file,
    required this.title,
    required this.tags,
    required this.nsfw,
    required this.anonymous,
    required this.isVideo,
  });

  final File file;
  final String title;
  final List<String> tags;
  final bool nsfw;
  final bool anonymous;
  final bool isVideo;
}

/// Runs the same `post-submit` state machine as the official app:
/// `imageData` -> `metaData` -> `triggerCreation` (repeated until the server
/// returns the created post). The upload ID makes the repeated trigger calls
/// idempotent.
class PostUploader {
  PostUploader(
    this.api, {
    this.maxTriggerAttempts = 60,
    this.triggerDelay = const Duration(seconds: 2),
  });

  final Api api;
  final int maxTriggerAttempts;
  final Duration triggerDelay;

  Future<Post> submit(
    PostDraft draft, {
    void Function(PostUploadStatus status)? onProgress,
  }) async {
    final account = api.user;
    final accountId = account == null
        ? ''
        : (account.accountId.isNotEmpty ? account.accountId : account.userId);
    final uploadId =
        '${accountId.isEmpty ? 'upload' : accountId}_'
        '${DateTime.now().millisecondsSinceEpoch}';

    onProgress?.call(
      const PostUploadStatus(PostUploadStage.media, 'Uploading media…'),
    );
    final mediaResponse = await api.uploadPostMedia(
      uploadId: uploadId,
      file: draft.file,
      filename: uploadFilename(draft.file),
      contentType: contentTypeFor(draft.file, video: draft.isVideo),
    );
    _requireMediaUploaded(mediaResponse);

    onProgress?.call(
      const PostUploadStatus(PostUploadStage.details, 'Saving post details…'),
    );
    final metaResponse = await api.submitPostMetadata(
      uploadId: uploadId,
      title: draft.title,
      tags: draft.tags,
      nsfw: draft.nsfw,
      anonymous: draft.anonymous,
    );
    _requireStatus(
      metaResponse,
      'metaStatus',
      'The post details could not be saved.',
    );

    onProgress?.call(
      const PostUploadStatus(PostUploadStage.creation, 'Creating your post…'),
    );
    var response = await api.triggerPostCreation(uploadId);
    for (var attempt = 0; ; attempt++) {
      final postJson = (response['post'] as Map?)?.cast<String, dynamic>();
      if (postJson != null && postJson.isNotEmpty) {
        return Post.fromJson(postJson);
      }
      if (attempt >= maxTriggerAttempts) {
        throw ApiException(
          'Your post is still being processed. Check your profile in a moment.',
        );
      }
      _throwOnFailure(response);
      await Future<void>.delayed(triggerDelay);
      response = await api.triggerPostCreation(uploadId);
    }
  }

  /// `upload.<ext>` matches the filename built by the official client.
  static String uploadFilename(File file) {
    final ext = p.extension(file.path).toLowerCase();
    return 'upload${ext.isEmpty ? '.jpg' : ext}';
  }

  static String contentTypeFor(File file, {required bool video}) {
    final ext = p.extension(file.path).toLowerCase();
    return switch (ext) {
      '.jpg' || '.jpeg' => 'image/jpeg',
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
      _ => video ? 'video/mp4' : 'image/jpeg',
    };
  }

  static void _requireStatus(
    Map<String, dynamic> data,
    String key,
    String fallback,
  ) {
    final status = (data[key] as num?)?.toInt();
    if (status == 1) return;
    _throwIfNegative(data, fallback);
    final message = data['message']?.toString() ?? '';
    throw ApiException(message.isNotEmpty ? message : fallback);
  }

  /// The image step may report `imageStatus=1` while `mediaStatus` is still 0
  /// for a large video, so treat either as "the file reached the server" and
  /// let the trigger-creation polling wait for the finished post.
  static void _requireMediaUploaded(Map<String, dynamic> data) {
    _throwIfNegative(
      data,
      'The media could not be uploaded. Try a smaller file.',
    );
    final imageStatus = (data['imageStatus'] as num?)?.toInt();
    final mediaStatus = (data['mediaStatus'] as num?)?.toInt();
    if (imageStatus == 1 || mediaStatus == 1) return;
    final message = data['message']?.toString() ?? '';
    throw ApiException(
      message.isNotEmpty
          ? message
          : 'The media could not be uploaded. Try a smaller file.',
    );
  }

  static void _throwOnFailure(Map<String, dynamic> data) {
    _throwIfNegative(data, 'The post could not be created.');
  }

  static void _throwIfNegative(Map<String, dynamic> data, String fallback) {
    for (final key in ['imageStatus', 'mediaStatus', 'metaStatus']) {
      final status = (data[key] as num?)?.toInt();
      if (status != null && status < 0) {
        final message = data['message']?.toString() ?? '';
        throw ApiException(message.isNotEmpty ? message : fallback);
      }
    }
  }
}
