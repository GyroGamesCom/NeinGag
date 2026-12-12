import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../interests_page.dart';
import '../login_page.dart';
import '../recents_page.dart';
import '../saved_page.dart';
import '../settings_page.dart';
import '../widgets.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.onOpen,
    required this.onTab,
    required this.onCreatePost,
  });

  final void Function(Widget) onOpen;
  final void Function(int) onTab;
  final VoidCallback onCreatePost;

  Widget _drawerHeader(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    return DrawerHeader(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AppAvatar(user: user, radius: 28, light: true),
          const SizedBox(height: 10),
          Text(
            user == null || user.isGuest ? 'Guest' : user.handle,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            app.isLoggedIn ? 'Signed in' : 'Browsing as guest',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _drawerHeader(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onCreatePost();
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Create post'),
            ),
          ),
          const Divider(height: 12),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Home'),
            onTap: () {
              Navigator.pop(context);
              onTab(0);
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Recents'),
            onTap: () {
              Navigator.pop(context);
              onOpen(const RecentsPage());
            },
          ),
          ListTile(
            leading: const Icon(Icons.interests),
            title: const Text('Interests'),
            onTap: () {
              Navigator.pop(context);
              onOpen(const InterestsPage());
            },
          ),
          ListTile(
            leading: const Icon(Icons.bookmark_outline),
            title: const Text('Saved'),
            onTap: () {
              Navigator.pop(context);
              onOpen(const SavedPage());
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: () {
              Navigator.pop(context);
              onOpen(const SettingsPage());
            },
          ),
          context.watch<AppState>().isLoggedIn
              ? ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Log out'),
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    final app = context.read<AppState>();
                    await app.logout();
                    navigator.pop();
                  },
                )
              : ListTile(
                  leading: const Icon(Icons.login),
                  title: const Text('Log in'),
                  onTap: () {
                    Navigator.pop(context);
                    onOpen(const LoginPage());
                  },
                ),
        ],
      ),
    );
  }
}
