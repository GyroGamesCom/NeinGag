import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'widgets.dart';

class BlockedInterestsPage extends StatelessWidget {
  const BlockedInterestsPage({super.key});

  Future<void> _unblock(BuildContext context, String interest) async {
    final app = context.read<AppState>();
    await app.unblockInterest(interest);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Interest $interest unblocked')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final interests = app.settings.blockedInterests.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked interests')),
      body: interests.isEmpty
          ? const EmptyState(
              message: 'No blocked interests.\nBlock an interest from its page menu.',
              icon: Icons.interests,
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: interests.length,
              itemBuilder: (context, index) {
                final interest = interests[index];
                return ListTile(
                  leading: const Icon(Icons.interests_outlined),
                  title: Text(interest),
                  subtitle: const Text('Posts from this interest are hidden'),
                  trailing: TextButton(
                    onPressed: () => _unblock(context, interest),
                    child: const Text('Unblock'),
                  ),
                );
              },
            ),
    );
  }
}
