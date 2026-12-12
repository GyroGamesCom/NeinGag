import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/log.dart';
import '../state/app_state.dart';
import 'blocked_entry_page.dart';

class BlockedTagsPage extends StatelessWidget {
  const BlockedTagsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return BlockedEntryPage(
      title: 'Blocked tags',
      hint: 'Enter tag',
      guideline: 'You can add multiple tags, separated by commas. Matching is case-insensitive.',
      emptyMessage:
          'No blocked tags.\nBlock a tag from its tag page or add one above.',
      icon: Icons.tag,
      load: () async {
        try {
          return await app.loadBlockedTags(refresh: true);
        } catch (e) {
          logError('Failed to load blocked tags: $e');
          if (app.settings.blockedTags.isEmpty) rethrow;
          return app.settings.blockedTags.toList();
        }
      },
      add: app.addBlockedTags,
      remove: (tag) async {
        await app.removeBlockedTag(tag);
      },
    );
  }
}
