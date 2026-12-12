import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

/// Confirmation shown after a post has been published.
class PublishedView extends StatelessWidget {
  const PublishedView({
    super.key,
    required this.post,
    required this.onOpenPost,
    required this.onBackToFeed,
  });

  final Post post;
  final VoidCallback onOpenPost;
  final VoidCallback onBackToFeed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, size: 76, color: Colors.green.shade600),
            const SizedBox(height: 16),
            Text(
              'Successfully uploaded',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Your post is now live.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
            if (post.title.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                post.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: onOpenPost,
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('View post'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onBackToFeed,
              child: const Text('Back to feed'),
            ),
          ],
        ),
      ),
    );
  }
}
