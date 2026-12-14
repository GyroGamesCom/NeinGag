import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/accounts.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

/// What the account sheet asks the caller to do after it closes.
enum AccountSwitcherOutcome {
  /// A different account (or guest) is now active.
  switched,

  /// The user asked for the login form so another account can be added.
  addAccount,

  /// The user asked to open the active account's profile.
  viewProfile,
}

/// Shows the account switcher used by the side menu.
Future<AccountSwitcherOutcome?> showAccountSwitcher(BuildContext context) {
  return showModalBottomSheet<AccountSwitcherOutcome>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const AccountSwitcherSheet(),
  );
}

class AccountSwitcherSheet extends StatefulWidget {
  const AccountSwitcherSheet({super.key});

  @override
  State<AccountSwitcherSheet> createState() => _AccountSwitcherSheetState();
}

class _AccountSwitcherSheetState extends State<AccountSwitcherSheet> {
  static const _guestId = '_guest';

  String? _busyId;
  String? _error;

  Future<void> _switchTo(SavedAccount account) async {
    final app = context.read<AppState>();
    if (app.isLoggedIn && account.matchesUser(app.user)) {
      Navigator.pop(context);
      return;
    }
    await _run(() => app.switchAccount(account), id: account.id);
  }

  Future<void> _switchToGuest() async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      Navigator.pop(context);
      return;
    }
    await _run(app.switchToGuest, id: _guestId);
  }

  Future<void> _run(
    Future<void> Function() action, {
    required String id,
  }) async {
    if (_busyId != null) return;
    setState(() {
      _busyId = id;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      Navigator.pop(context, AccountSwitcherOutcome.switched);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _remove(SavedAccount account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${account.handle}?'),
        content: const Text(
          'The account is removed from this device. You can add it again by '
          'logging in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AppState>().removeSavedAccount(account);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final accounts = app.savedAccounts;
    final scheme = Theme.of(context).colorScheme;
    final guestCurrent = !app.isLoggedIn;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accounts',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Switch accounts without losing your place in the feed.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    if (accounts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                        child: Text(
                          'No saved accounts yet.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    for (final account in accounts)
                      _AccountTile(
                        account: account,
                        current:
                            app.isLoggedIn && account.matchesUser(app.user),
                        busy: _busyId == account.id,
                        onTap: () => _switchTo(account),
                        onRemove: () => _remove(account),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Divider(height: 1, color: scheme.outlineVariant),
              if (app.isLoggedIn)
                _ActionTile(
                  icon: Icons.account_circle_outlined,
                  title: 'View profile',
                  subtitle: '@${app.user?.handle ?? 'account'}',
                  onTap: _busyId == null
                      ? () => Navigator.pop(
                          context,
                          AccountSwitcherOutcome.viewProfile,
                        )
                      : null,
                ),
              _ActionTile(
                icon: Icons.person_add_alt_1_rounded,
                title: 'Add account',
                subtitle: app.isLoggedIn
                    ? 'Stay signed in and add another account'
                    : 'Sign in to vote, comment and save',
                onTap: _busyId == null
                    ? () => Navigator.pop(
                        context,
                        AccountSwitcherOutcome.addAccount,
                      )
                    : null,
              ),
              _ActionTile(
                icon: Icons.person_outline_rounded,
                title: guestCurrent ? 'Browsing as guest' : 'Continue as guest',
                subtitle: guestCurrent
                    ? 'Switch back to one of your accounts above'
                    : 'Browse and read without an account',
                current: guestCurrent,
                busy: _busyId == _guestId,
                onTap: _busyId == null ? _switchToGuest : null,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.current,
    required this.busy,
    required this.onTap,
    required this.onRemove,
  });

  final SavedAccount account;
  final bool current;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = account.handle;
    final fullName = account.user?.fullName ?? '';
    final subtitle =
        fullName.isNotEmpty && fullName.toLowerCase() != name.toLowerCase()
        ? fullName
        : _methodName(account.loginMethod);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
      child: Material(
        color: current
            ? scheme.primary.withValues(alpha: 0.10)
            : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: current
                ? scheme.primary.withValues(alpha: 0.45)
                : scheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 4, 9),
            child: Row(
              children: [
                AppAvatar(user: account.user, radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (current)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: scheme.primary,
                    ),
                  )
                else
                  PopupMenuButton<String>(
                    tooltip: 'Account options',
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (value) {
                      if (value == 'remove') onRemove();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'remove',
                        child: Text('Remove account'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _methodName(int method) => switch (method) {
    2 => 'Signed in with Facebook',
    4 => 'Signed in with Google',
    7 => 'Signed in with Apple',
    _ => 'Signed in with 9GAG',
  };
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.current = false,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool current;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: current
                        ? scheme.primary.withValues(alpha: 0.14)
                        : scheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: current
                          ? scheme.primary.withValues(alpha: 0.35)
                          : scheme.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: current ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (current)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: scheme.primary,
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
