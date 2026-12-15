import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../core/post_uploader.dart';
import '../models/api_models.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'create_post/login_required_view.dart';
import 'create_post/post_editor.dart';
import 'create_post/published_view.dart';
import 'create_post/quota_exceeded_view.dart';
import 'create_post/quota_info.dart';
import 'create_post/source_button.dart';
import 'create_post/upload_overlay.dart';
import 'login_page.dart';
import 'page_routes.dart';
import 'post_detail_page.dart';
import 'widgets.dart';

/// The complete "Create post" flow: pick a photo/GIF/video, write a title,
/// add tags and publish through the same upload pipeline as the official app.
class CreatePostPage extends StatefulWidget {
  const CreatePostPage({super.key});

  @override
  State<CreatePostPage> createState() => _CreatePostPageState();
}

class _CreatePostPageState extends State<CreatePostPage> {
  static const int _maxVideoDurationSeconds = 10 * 60;

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _tag = TextEditingController();

  XFile? _media;
  bool _isVideo = false;
  Duration? _videoDuration;
  final List<String> _tags = [];
  bool _nsfw = false;
  bool _anonymous = false;

  bool _busy = false;
  bool _checkingQuota = false;
  UploadQuota? _quota;
  String? _quotaError;
  String? _uploadError;
  PostUploadStatus? _status;
  Post? _published;

  AppState get _app => context.read<AppState>();

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadQuota());
  }

  @override
  void dispose() {
    _title.dispose();
    _tag.dispose();
    super.dispose();
  }

  Future<void> _loadQuota() async {
    final app = _app;
    if (!app.isLoggedIn) {
      if (mounted) setState(() => _checkingQuota = false);
      return;
    }
    setState(() {
      _checkingQuota = true;
      _quotaError = null;
    });
    try {
      final quota = await app.api.uploadQuota();
      if (mounted) setState(() => _quota = quota);
    } catch (error) {
      if (mounted) {
        setState(() => _quotaError = '$error'.replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _checkingQuota = false);
    }
  }

  bool get _hasDraft =>
      _media != null ||
      _title.text.trim().isNotEmpty ||
      _tags.isNotEmpty ||
      _nsfw ||
      _anonymous;

  bool get _canLeave => !_busy && _published == null && !_hasDraft;

  int get _validTitleLength {
    // The official client ignores punctuation when checking the minimum.
    return _title.text.replaceAll(RegExp(r'[\t!?,:;\-]'), '').trim().length;
  }

  bool get _titleTooLong => _title.text.length > PostEditor.maxTitleLength;
  bool get _titleTooShort => _validTitleLength < PostEditor.minTitleLength;

  bool get _quotaExceeded => _quota != null && !_quota!.canUpload;

  bool get _canSubmit =>
      !_busy &&
      !_checkingQuota &&
      !_quotaExceeded &&
      _media != null &&
      !_titleTooLong &&
      !_titleTooShort;

  Future<void> _confirmLeave() async {
    if (_busy) return;
    if (_published != null) {
      Navigator.of(context).pop(true);
      return;
    }
    if (!_hasDraft) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Are you sure?'),
        content: const Text("Your post won't be saved."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  /// Guards against a second pick while the first is still running: on iOS
  /// the plugin keeps the request open after the picker closes while it copies
  /// the file, and a new request cancels it with `multiple_request`.
  bool _pickingMedia = false;

  Future<void> _pickMedia({required bool video}) async {
    if (_pickingMedia) return;
    _pickingMedia = true;
    try {
      await _chooseAndPickMedia(video: video);
    } finally {
      _pickingMedia = false;
    }
  }

  Future<void> _chooseAndPickMedia({required bool video}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(video ? 'Choose a video' : 'Choose a photo'),
              subtitle: const Text('From your gallery'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
            if (Platform.isAndroid || Platform.isIOS)
              ListTile(
                leading: Icon(
                  video ? Icons.videocam_outlined : Icons.photo_camera_outlined,
                ),
                title: Text(video ? 'Record a video' : 'Take a photo'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
          ],
        ),
      ),
    );
    if (source == null) return;
    // The sheet is still animating away; presenting the platform picker now
    // can leave it unresponsive (see [waitForModalSheetDismissal]).
    await waitForModalSheetDismissal();
    if (!mounted) return;

    try {
      final XFile? picked = video
          ? await _picker.pickVideo(
              source: source,
              maxDuration: const Duration(seconds: _maxVideoDurationSeconds),
            )
          : await _picker.pickImage(source: source);
      if (picked == null) return;

      final file = File(picked.path);
      final size = await file.length();
      final ext = p.extension(picked.path).toLowerCase();
      final animated = ext == '.gif';
      final limit = video || animated ? 20 * 1024 * 1024 : 10 * 1024 * 1024;
      if (size > limit) {
        _showMessage(
          video
              ? 'This video is larger than 20 MB. Try a shorter video.'
              : 'This image is larger than ${animated ? 20 : 10} MB. Try a smaller file.',
        );
        return;
      }

      setState(() {
        _media = picked;
        _isVideo = video;
        _videoDuration = null;
        _uploadError = null;
      });
    } on PlatformException catch (error) {
      if (error.code == 'multiple_request') return;
      _showMessage('Could not open the picker: ${error.message ?? error.code}');
    } catch (error) {
      _showMessage('Could not open the picker: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _addTags(String raw) {
    final additions = <String>[];
    for (final part in raw.split(',')) {
      var tag = part.trim().replaceFirst(RegExp(r'^#+'), '');
      if (tag.isEmpty) continue;
      if (tag.length > PostEditor.maxTagLength) {
        _showMessage(
          'Tags can be at most ${PostEditor.maxTagLength} characters.',
        );
        return;
      }
      final lower = tag.toLowerCase();
      if (_tags.any((existing) => existing.toLowerCase() == lower)) continue;
      if (additions.any((existing) => existing.toLowerCase() == lower)) {
        continue;
      }
      additions.add(lower);
    }
    if (additions.isEmpty) {
      _tag.clear();
      return;
    }
    if (_tags.length + additions.length > PostEditor.maxTags) {
      _showMessage('You can add up to ${PostEditor.maxTags} tags.');
      return;
    }
    setState(() {
      _tags.addAll(additions);
      _tag.clear();
    });
  }

  void _removeTag(String tag) {
    setState(() => _tags.remove(tag));
  }

  Future<void> _submit() async {
    if (!_canSubmit || _media == null) return;
    if (_isVideo &&
        _videoDuration != null &&
        _videoDuration!.inSeconds > _maxVideoDurationSeconds) {
      _showMessage('Videos can be at most 10 minutes long.');
      return;
    }

    FocusScope.of(context).unfocus();
    final draft = PostDraft(
      file: File(_media!.path),
      title: _title.text.trim(),
      tags: List<String>.from(_tags),
      nsfw: _nsfw,
      anonymous: _anonymous,
      isVideo: _isVideo,
    );

    setState(() {
      _busy = true;
      _uploadError = null;
      _status = const PostUploadStatus(
        PostUploadStage.media,
        'Uploading media…',
      );
    });

    try {
      final post = await PostUploader(_app.api).submit(
        draft,
        onProgress: (status) {
          if (mounted) setState(() => _status = status);
        },
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _published = post;
        _status = null;
        final quota = _quota;
        if (quota != null && quota.quota > 0) {
          _quota = UploadQuota(
            quota: quota.quota - 1,
            limit: quota.limit,
            wait: quota.wait,
            cooldown: quota.cooldown,
          );
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = null;
        _uploadError = '$error'
            .replaceFirst('Exception: ', '')
            .replaceFirst('ApiException: ', '');
      });
    }
  }

  void _openPublishedPost() {
    final post = _published;
    if (post == null) return;
    Navigator.of(context).push(
      PostDetailRoute<void>(
        transition: PostDetailTransition.standard,
        builder: (_) => PostDetailPage(post: post),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopScope(
      canPop: _canLeave,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_published == null ? 'Create post' : 'Post published'),
        ),
        body: Stack(
          children: [
            if (!app.isLoggedIn)
              LoginRequiredView(
                onLogin: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LoginPage()),
                  );
                  if (!mounted) return;
                  setState(() {});
                  _loadQuota();
                },
              )
            else if (_published != null)
              PublishedView(
                post: _published!,
                onOpenPost: _openPublishedPost,
                onBackToFeed: () => Navigator.of(context).pop(true),
              )
            else if (_quotaExceeded)
              QuotaExceededView(quota: _quota, onRetry: _loadQuota)
            else if (_media == null)
              _buildEmpty()
            else
              PostEditor(
                titleController: _title,
                tagController: _tag,
                media: _media!,
                isVideo: _isVideo,
                tags: _tags,
                anonymous: _anonymous,
                nsfw: _nsfw,
                uploadError: _uploadError,
                titleTooShort: _titleTooShort,
                canSubmit: _canSubmit,
                postingAs: app.isLoggedIn
                    ? 'Posting as @${app.user?.handle ?? 'you'}'
                    : 'Log in to publish',
                quota: _quota,
                quotaError: _quotaError,
                checkingQuota: _checkingQuota,
                onPickMedia: () => _pickMedia(video: _isVideo),
                onDismissError: () => setState(() => _uploadError = null),
                onAddTags: _addTags,
                onRemoveTag: _removeTag,
                onSetAnonymous: (value) => setState(() => _anonymous = value),
                onSetNsfw: (value) => setState(() => _nsfw = value),
                onSubmit: _submit,
                onRetryQuota: _loadQuota,
                onVideoDuration: (duration) {
                  if (mounted) setState(() => _videoDuration = duration);
                },
              ),
            if (_busy) UploadOverlay(status: _status),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 48),
        Icon(
          Icons.add_photo_alternate_outlined,
          size: 72,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 16),
        Text(
          'Add content',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'Share a photo, GIF or video with the 9GAG community.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
        const SizedBox(height: 32),
        SourceButton(
          icon: Icons.image_outlined,
          label: 'Photo',
          subtitle: 'JPG/PNG up to 10 MB, GIF up to 20 MB',
          onTap: () => _pickMedia(video: false),
        ),
        const SizedBox(height: 12),
        SourceButton(
          icon: Icons.videocam_outlined,
          label: 'Video',
          subtitle: 'MP4 up to 10 minutes and 20 MB',
          onTap: () => _pickMedia(video: true),
        ),
        const SizedBox(height: 32),
        QuotaInfo(
          quota: _quota,
          quotaError: _quotaError,
          checking: _checkingQuota,
          onRetry: _loadQuota,
        ),
      ],
    );
  }
}
