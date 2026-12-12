import 'package:flutter/material.dart';

import 'package:neingag/models/api_models.dart';

/// A small card showing the user's remaining upload quota.
class QuotaInfo extends StatelessWidget {
  const QuotaInfo({
    super.key,
    this.quota,
    this.quotaError,
    this.checking = false,
    required this.onRetry,
  });

  final UploadQuota? quota;
  final String? quotaError;
  final bool checking;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final quota = this.quota;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            quotaError != null ? Icons.cloud_off_outlined : Icons.bolt_outlined,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: checking
                ? const Text('Checking upload quota…')
                : Text(
                    quotaError != null
                        ? 'Could not check your upload quota. You can still try to publish.'
                        : quota == null
                        ? 'Uploading requires 9GAG points.'
                        : quota.limit > 0
                        ? '${quota.quota} of ${quota.limit} uploads left.'
                        : '${quota.quota} uploads left.',
                    style: const TextStyle(fontSize: 12),
                  ),
          ),
          if (quotaError != null)
            IconButton(
              tooltip: 'Retry',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
    );
  }
}
