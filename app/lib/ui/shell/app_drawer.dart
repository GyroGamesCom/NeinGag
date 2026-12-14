import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../interests_page.dart';
import '../login_page.dart';
import '../profile/profile_page.dart';
import '../recents_page.dart';
import '../saved_page.dart';
import '../settings_page.dart';
import '../widgets.dart';
import 'account_switcher.dart';
import 'drawer_widgets.dart';

/// The side menu, opened by tapping the cat logo in the top bar.
///
/// Layout: brand row, a compact account card, the primary "Create post"
/// action, the library destinations, and settings / sign-in pinned at the
/// bottom.
class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.onOpen,
    required this.onCreatePost,
  });

  final void Function(Widget) onOpen;
  final VoidCallback onCreatePost;

  void _go(BuildContext context, Widget page) {
    Navigator.pop(context);
    onOpen(page);
  }

  Future<void> _openAccounts(BuildContext context) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn && app.savedAccounts.isEmpty) {
      _go(context, const LoginPage());
      return;
    }
    final outcome = await showAccountSwitcher(context);
    if (!context.mounted || outcome == null) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (outcome == AccountSwitcherOutcome.addAccount) {
      final loggedIn = context.read<AppState>().isLoggedIn;
      navigator.pop();
      onOpen(LoginPage(addAccount: loggedIn));
      return;
    }
    if (outcome == AccountSwitcherOutcome.viewProfile) {
      navigator.pop();
      onOpen(const ProfilePage());
      return;
    }
    final current = context.read<AppState>();
    final message = current.isLoggedIn
        ? 'Switched to @${current.user?.handle ?? 'account'}'
        : 'Browsing as guest';
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _accountSubtitle(AppState app) {
    final count = app.savedAccounts.length;
    if (!app.isLoggedIn) {
      return count == 0
          ? 'Log in to vote & comment'
          : 'Switch account · $count saved';
    }
    return count > 1 ? 'Switch account · $count accounts' : 'Switch account';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    return Drawer(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Brand.
              const DrawerBrand(title: 'NeinGag'),
              _AccountCard(
                app: app,
                onTap: () => _openAccounts(context),
                subtitle: _accountSubtitle(app),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onCreatePost();
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create post'),
              ),
              const SizedBox(height: 22),
              const DrawerSectionLabel('Library'),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    DrawerNavItem(
                      icon: Icons.history_rounded,
                      label: 'Recents',
                      onTap: () => _go(context, const RecentsPage()),
                    ),
                    DrawerNavItem(
                      icon: Icons.bookmark_outline_rounded,
                      label: 'Saved',
                      onTap: () => _go(context, const SavedPage()),
                    ),
                    DrawerNavItem(
                      icon: Icons.interests_outlined,
                      label: 'Interests',
                      onTap: () => _go(context, const InterestsPage()),
                    ),
                  ],
                ),
              ),
              Divider(color: scheme.outlineVariant),
              const SizedBox(height: 6),
              DrawerNavItem(
                icon: Icons.settings_outlined,
                label: 'Settings',
                onTap: () => _go(context, const SettingsPage()),
              ),
              if (app.isLoggedIn)
                DrawerNavItem(
                  icon: Icons.logout_rounded,
                  label: 'Log out',
                  muted: true,
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    await app.logout();
                    navigator.pop();
                  },
                ),
              const DrawerVersionLabel(),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.app,
    required this.onTap,
    required this.subtitle,
  });

  final AppState app;
  final VoidCallback onTap;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = app.user;
    final guest = user == null || user.isGuest || !app.isLoggedIn;
    final canSwitch = !guest || app.savedAccounts.isNotEmpty;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              AppAvatar(user: user, radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guest ? 'Guest' : user.handle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: guest ? scheme.primary : scheme.onSurfaceVariant,
                        fontWeight: guest ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                canSwitch
                    ? Icons.unfold_more_rounded
                    : Icons.chevron_right_rounded,
                color: scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
