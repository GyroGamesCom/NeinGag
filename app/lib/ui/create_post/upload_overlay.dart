import 'package:flutter/material.dart';

import 'package:neingag/core/post_uploader.dart';

/// Blocking overlay that visualises the progress of an upload.
class UploadOverlay extends StatelessWidget {
  const UploadOverlay({super.key, this.status});

  final PostUploadStatus? status;

  @override
  Widget build(BuildContext context) {
    final stage = status?.stage;
    Widget step(String label, PostUploadStage value, int index) {
      final done = stage != null && stage.index > value.index;
      final active = stage == value;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              done
                  ? Icons.check_circle
                  : active
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
              color: done
                  ? Colors.green
                  : active
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(width: 8),
            Text(
              '$index. $label',
              style: TextStyle(
                fontSize: 13,
                fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                color: active
                    ? null
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: Colors.black54,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Card(
                margin: const EdgeInsets.all(24),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              status?.message ?? 'Uploading…',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      step('Upload media', PostUploadStage.media, 1),
                      step('Save details', PostUploadStage.details, 2),
                      step('Create post', PostUploadStage.creation, 3),
                      const SizedBox(height: 16),
                      Text(
                        'Keep the app open while your post is being uploaded.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
