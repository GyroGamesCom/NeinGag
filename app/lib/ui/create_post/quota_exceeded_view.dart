import 'package:flutter/material.dart';

import 'package:neingag/models/api_models.dart';

/// Shown when the account has no uploads left.
class QuotaExceededView extends StatelessWidget {
  const QuotaExceededView({super.key, this.quota, required this.onRetry});

  final UploadQuota? quota;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final next = quota?.nextUploadAt;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.hourglass_empty,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'Upload Quota Exceeded',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              next == null
                  ? 'You just ran out of your upload quota. Please try again later.'
                  : 'You just ran out of your upload quota. You can upload again at '
                        '${TimeOfDay.fromDateTime(next).format(context)}.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Check again'),
            ),
          ],
        ),
      ),
    );
  }
}
