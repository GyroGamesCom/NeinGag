import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/api/api_exception.dart';
import 'package:neingag/core/post_uploader.dart';
import 'package:neingag/models/api_models.dart';
import 'package:neingag/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('post upload filenames', () {
    test('keeps the original extension and uploads as upload.<ext>', () {
      expect(PostUploader.uploadFilename(File('/tmp/photo.JPG')), 'upload.jpg');
      expect(PostUploader.uploadFilename(File('/tmp/clip.mp4')), 'upload.mp4');
      expect(PostUploader.uploadFilename(File('/tmp/no-ext')), 'upload.jpg');
    });
  });

  group('post upload content types', () {
    test('maps the media types accepted by 9GAG', () {
      expect(
        PostUploader.contentTypeFor(File('a.jpg'), video: false),
        'image/jpeg',
      );
      expect(
        PostUploader.contentTypeFor(File('a.png'), video: false),
        'image/png',
      );
      expect(
        PostUploader.contentTypeFor(File('a.gif'), video: false),
        'image/gif',
      );
      expect(
        PostUploader.contentTypeFor(File('a.mov'), video: true),
        'video/quicktime',
      );
      expect(
        PostUploader.contentTypeFor(File('a.mp4'), video: true),
        'video/mp4',
      );
    });
  });

  group('upload quota', () {
    test('knows when an upload is possible and when the next one opens', () {
      const available = UploadQuota(quota: 3, limit: 5);
      expect(available.canUpload, isTrue);
      expect(available.nextUploadAt, isNull);

      const empty = UploadQuota(quota: 0, limit: 5, wait: 60);
      expect(empty.canUpload, isFalse);
      expect(empty.nextUploadAt, isNotNull);
    });
  });

  group('post-submit pipeline', () {
    test('upload, metadata and repeated creation trigger', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = _FakeUploadApi(prefs)
        ..user = const AppUser(accountId: '42', loginName: 'tester');
      final stages = <PostUploadStage>[];

      final post = await PostUploader(api, triggerDelay: Duration.zero).submit(
        PostDraft(
          file: File('/tmp/photo.jpg'),
          title: 'A valid title',
          tags: const ['test'],
          nsfw: false,
          anonymous: false,
          isVideo: false,
        ),
        onProgress: (status) => stages.add(status.stage),
      );

      expect(post.id, 'abc123');
      expect(post.title, 'A valid title');
      expect(api.calls, ['media', 'meta', 'trigger', 'trigger']);
      expect(stages, [
        PostUploadStage.media,
        PostUploadStage.details,
        PostUploadStage.creation,
      ]);
    });

    test('surfaces a failed media upload immediately', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = _FakeUploadApi(prefs)..mediaStatus = -2;
      final uploader = PostUploader(api, triggerDelay: Duration.zero);

      await expectLater(
        uploader.submit(
          PostDraft(
            file: File('/tmp/photo.jpg'),
            title: 'A valid title',
            tags: const [],
            nsfw: false,
            anonymous: false,
            isVideo: false,
          ),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(api.calls, ['media']);
    });
  });
}

class _FakeUploadApi extends Api {
  _FakeUploadApi(super.prefs);

  final List<String> calls = [];
  int mediaStatus = 1;
  int _triggers = 0;

  @override
  Future<Map<String, dynamic>> uploadPostMedia({
    required String uploadId,
    required File file,
    required String filename,
    required String contentType,
  }) async {
    calls.add('media');
    return {'imageStatus': 1, 'mediaStatus': mediaStatus};
  }

  @override
  Future<Map<String, dynamic>> submitPostMetadata({
    required String uploadId,
    required String title,
    required List<String> tags,
    required bool nsfw,
    required bool anonymous,
  }) async {
    calls.add('meta');
    return {'metaStatus': 1};
  }

  @override
  Future<Map<String, dynamic>> triggerPostCreation(String uploadId) async {
    calls.add('trigger');
    _triggers++;
    if (_triggers == 1) {
      return {'imageStatus': 1, 'mediaStatus': 1, 'metaStatus': 1};
    }
    return {
      'post': {
        'id': 'abc123',
        'title': 'A valid title',
        'url': 'https://9gag.com/gag/abc123',
        'type': 'Photo',
        'feedId': '',
      },
    };
  }
}
