import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/log.dart';
import '../state/app_state.dart';
import 'blocked_entry_page.dart';

class BlockedTitlesPage extends StatelessWidget {
  const BlockedTitlesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return BlockedEntryPage(
      title: 'Blocked titles',
      hint: 'Enter word or phrase',
      guideline: 'You can add multiple words, phrases and emojis, separated by commas.',
      emptyMessage: 'No blocked titles.\nPosts whose titles contain these words are hidden.',
      icon: Icons.title,
      load: () async {
        try {
          return await app.loadBlockedTitles(refresh: true);
        } catch (e) {
          logError('Failed to load blocked titles: $e');
          if (app.settings.blockedTitles.isEmpty) rethrow;
          return app.settings.blockedTitles.toList();
        }
      },
      add: app.addBlockedTitles,
      remove: (title) async {
        await app.removeBlockedTitle(title);
      },
    );
  }
}
