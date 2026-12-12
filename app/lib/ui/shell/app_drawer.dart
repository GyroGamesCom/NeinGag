import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../cat_logo.dart';
import '../interests_page.dart';
import '../login_page.dart';
import '../profile/profile_page.dart';
import '../recents_page.dart';
import '../saved_page.dart';
import '../settings_page.dart';
import '../widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Drawer(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Brand.
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 18),
                child: Row(
                  children: [
                    const CatLogo(size: 28),
                    const SizedBox(width: 10),
                    Text(
                      'NeinGag',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              _AccountCard(
                app: app,
                onTap: () => _go(
                  context,
                  app.isLoggedIn ? const ProfilePage() : const LoginPage(),
                ),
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
              _SectionLabel('Library'),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    _DrawerItem(
                      icon: Icons.history_rounded,
                      label: 'Recents',
                      onTap: () => _go(context, const RecentsPage()),
                    ),
                    _DrawerItem(
                      icon: Icons.bookmark_outline_rounded,
                      label: 'Saved',
                      onTap: () => _go(context, const SavedPage()),
                    ),
                    _DrawerItem(
                      icon: Icons.interests_outlined,
                      label: 'Interests',
                      onTap: () => _go(context, const InterestsPage()),
                    ),
                  ],
                ),
              ),
              Divider(color: scheme.outlineVariant),
              const SizedBox(height: 6),
              _DrawerItem(
                icon: Icons.settings_outlined,
                label: 'Settings',
                onTap: () => _go(context, const SettingsPage()),
              ),
              if (app.isLoggedIn)
                _DrawerItem(
                  icon: Icons.logout_rounded,
                  label: 'Log out',
                  muted: true,
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    await app.logout();
                    navigator.pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.app, required this.onTap});

  final AppState app;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = app.user;
    final guest = user == null || user.isGuest || !app.isLoggedIn;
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
                      guest ? 'Log in to vote & comment' : 'View profile',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: guest ? scheme.primary : scheme.onSurfaceVariant,
                        fontWeight: guest ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = muted ? scheme.onSurfaceVariant : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Icon(icon, size: 19, color: fg),
                ),
                const SizedBox(width: 14),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
