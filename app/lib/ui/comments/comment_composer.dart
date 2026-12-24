import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import 'package:neingag/models/api_models.dart';

/// The single image/GIF/video staged in the comment composer.
class CommentAttachment {
  CommentAttachment({
    required this.file,
    required this.sizeBytes,
    required this.isVideo,
  });

  final XFile file;
  final int sizeBytes;
  final bool isVideo;

  /// Set once the media service has accepted the file, so retrying a failed
  /// comment post does not upload it again.
  CommentMediaUpload? upload;

  bool get isGif => p.extension(file.path).toLowerCase() == '.gif';

  String get kindLabel => isVideo
      ? 'Video'
      : isGif
      ? 'GIF'
      : 'Image';
}

/// The text field under the comment list, together with the staged attachment
/// and the comment that is being answered.
class CommentComposer extends StatelessWidget {
  const CommentComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.replyingTo,
    required this.attachment,
    required this.uploading,
    required this.picking,
    required this.sending,
    required this.isLoggedIn,
    required this.onCancelReply,
    required this.onPickAttachment,
    required this.onRemoveAttachment,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Label of the comment being answered, or null for a top-level comment.
  final String? replyingTo;
  final CommentAttachment? attachment;
  final bool uploading;
  final bool picking;
  final bool sending;
  final bool isLoggedIn;
  final VoidCallback onCancelReply;
  final VoidCallback onPickAttachment;
  final VoidCallback onRemoveAttachment;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final attachment = this.attachment;
    final replyingTo = this.replyingTo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (replyingTo != null) _replyBanner(theme, replyingTo),
        if (attachment != null) _attachmentPreview(theme, attachment),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Add photo, GIF or video',
                  onPressed: sending || picking ? null : onPickAttachment,
                  icon: picking
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.image_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: replyingTo == null
                          ? 'Add a comment…'
                          : 'Add a reply…',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Send',
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
        if (!isLoggedIn)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Browsing as guest — log in to post',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
            ),
          ),
      ],
    );
  }

  Widget _replyBanner(ThemeData theme, String replyingTo) {
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 8),
      child: Row(
        children: [
          Icon(Icons.reply, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Replying to $replyingTo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: color),
            ),
          ),
          IconButton(
            tooltip: 'Cancel reply',
            onPressed: sending ? null : onCancelReply,
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _attachmentPreview(ThemeData theme, CommentAttachment attachment) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 0),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 56,
              height: 56,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (attachment.isVideo)
                    const ColoredBox(
                      color: Colors.black,
                      child: Center(
                        child: Icon(
                          Icons.play_circle_fill,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    )
                  else
                    Image.file(
                      File(attachment.file.path),
                      fit: BoxFit.cover,
                      cacheWidth: 168,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                  if (attachment.isGif)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          child: Text(
                            'GIF',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  uploading
                      ? 'Uploading…'
                      : attachment.upload != null
                      ? 'Ready to send'
                      : '${attachment.kindLabel} · '
                            '${_formatBytes(attachment.sizeBytes)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove attachment',
            onPressed: sending ? null : onRemoveAttachment,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).ceil()} KB';
}
