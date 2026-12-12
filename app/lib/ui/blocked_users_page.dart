import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'login_page.dart';
import 'profile/profile_page.dart';
import 'widgets.dart';

class BlockedUsersPage extends StatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  List<AppUser> _users = [];
  final Set<String> _removing = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      if (mounted) {
        setState(() {
          _users = [];
          _loading = false;
          _error = null;
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await app.loadBlockedUsers();
      if (mounted) {
        setState(() {
          _users = users;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _unblock(AppUser user) async {
    final accountId = user.accountId;
    if (accountId.isEmpty || _removing.contains(accountId)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Unblock @${user.handle}?'),
        content: const Text('Their posts can appear in your feeds again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Unblock'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _removing.add(accountId));
    try {
      await context.read<AppState>().unblockUser(accountId);
      if (!mounted) return;
      setState(() {
        _users.removeWhere((u) => u.accountId == accountId);
        _removing.remove(accountId);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('@${user.handle} unblocked')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _removing.remove(accountId));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _openProfile(AppUser user) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ProfilePage(user: user)));
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = context.select<AppState, bool>((app) => app.isLoggedIn);
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: !loggedIn ? _loginPrompt() : _body(),
    );
  }

  Widget _body() {
    if (_loading && _users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _users.isEmpty) {
      return ErrorState(message: _error!, onRetry: _load);
    }
    if (_users.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 48),
            EmptyState(
              message: 'No blocked users.',
              icon: Icons.person_off_outlined,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _users.length,
        itemBuilder: (context, index) {
          final user = _users[index];
          final removing = _removing.contains(user.accountId);
          return ListTile(
            leading: AppAvatar(user: user, radius: 20),
            title: Text(user.displayName),
            subtitle: Text('@${user.handle}'),
            onTap: () => _openProfile(user),
            trailing: TextButton(
              onPressed: removing || user.accountId.isEmpty
                  ? null
                  : () => _unblock(user),
              child: removing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Unblock'),
            ),
          );
        },
      ),
    );
  }

  Widget _loginPrompt() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_off_outlined, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Log in to see and manage the users you blocked on 9GAG.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const LoginPage()),
                );
                if (mounted) _load();
              },
              child: const Text('Log in'),
            ),
          ],
        ),
      ),
    );
  }
}
