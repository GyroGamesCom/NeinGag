import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:neingag/models/api_models.dart';

import 'draft_media_preview.dart';
import 'error_banner.dart';
import 'quota_info.dart';

/// The editable "Create post" form: media preview, title, tags, options and
/// the upload button.
class PostEditor extends StatelessWidget {
  const PostEditor({
    super.key,
    required this.titleController,
    required this.tagController,
    required this.media,
    required this.isVideo,
    required this.tags,
    required this.anonymous,
    required this.nsfw,
    required this.uploadError,
    required this.titleTooShort,
    required this.canSubmit,
    required this.postingAs,
    required this.quota,
    required this.quotaError,
    required this.checkingQuota,
    required this.onPickMedia,
    required this.onDismissError,
    required this.onAddTags,
    required this.onRemoveTag,
    required this.onSetAnonymous,
    required this.onSetNsfw,
    required this.onSubmit,
    required this.onRetryQuota,
    required this.onVideoDuration,
  });

  static const int maxTitleLength = 120;
  static const int minTitleLength = 6;
  static const int maxTags = 3;
  static const int maxTagLength = 25;

  final TextEditingController titleController;
  final TextEditingController tagController;
  final XFile media;
  final bool isVideo;
  final List<String> tags;
  final bool anonymous;
  final bool nsfw;
  final String? uploadError;
  final bool titleTooShort;
  final bool canSubmit;
  final String postingAs;
  final UploadQuota? quota;
  final String? quotaError;
  final bool checkingQuota;
  final VoidCallback onPickMedia;
  final VoidCallback onDismissError;
  final ValueChanged<String> onAddTags;
  final ValueChanged<String> onRemoveTag;
  final ValueChanged<bool> onSetAnonymous;
  final ValueChanged<bool> onSetNsfw;
  final VoidCallback onSubmit;
  final VoidCallback onRetryQuota;
  final ValueChanged<Duration> onVideoDuration;

  @override
  Widget build(BuildContext context) {
    final tagHint = 'Tag ${tags.length + 1}';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        DraftMediaPreview(
          key: ValueKey('${isVideo}_${media.path}'),
          file: media,
          isVideo: isVideo,
          onChange: onPickMedia,
          onDuration: onVideoDuration,
        ),
        if (uploadError != null) ...[
          const SizedBox(height: 12),
          ErrorBanner(message: uploadError!, onDismiss: onDismissError),
        ],
        const SizedBox(height: 18),
        TextField(
          controller: titleController,
          maxLength: maxTitleLength,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Title',
            hintText: 'A short and witty title does the trick.',
            border: const OutlineInputBorder(),
            counterText: '${titleController.text.length}/$maxTitleLength',
            helperText: titleTooShort
                ? 'The title needs at least $minTitleLength characters.'
                : null,
            helperStyle: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: tagController,
          maxLength: maxTagLength,
          textInputAction: TextInputAction.done,
          onSubmitted: onAddTags,
          decoration: InputDecoration(
            labelText: 'Add tags (optional)',
            hintText: tagHint,
            border: const OutlineInputBorder(),
            counterText: '',
            helperText: 'Up to $maxTags tags, $maxTagLength characters each.',
            suffixIcon: IconButton(
              tooltip: 'Add tag',
              onPressed: () => onAddTags(tagController.text),
              icon: const Icon(Icons.add),
            ),
          ),
        ),
        if (tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final tag in tags)
                  InputChip(
                    label: Text('#$tag'),
                    onDeleted: () => onRemoveTag(tag),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.visibility_off_outlined),
          title: const Text('Post anonymously'),
          subtitle: const Text('Your username will not be shown on the post.'),
          value: anonymous,
          onChanged: onSetAnonymous,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.warning_amber_outlined),
          title: const Text('Mark as sensitive content'),
          subtitle: const Text(
            'Content containing suggestive, provocative or sexually explicit '
            'material will be removed.',
          ),
          value: nsfw,
          onChanged: onSetNsfw,
        ),
        const SizedBox(height: 8),
        QuotaInfo(
          quota: quota,
          quotaError: quotaError,
          checking: checkingQuota,
          onRetry: onRetryQuota,
        ),
        const SizedBox(height: 18),
        Padding(
          padding: EdgeInsets.only(
            bottom: math.max(0, MediaQuery.viewInsetsOf(context).bottom),
          ),
          child: FilledButton.icon(
            onPressed: canSubmit ? onSubmit : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            icon: const Icon(Icons.upload),
            label: const Text('Upload'),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            postingAs,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
        ),
      ],
    );
  }
}
