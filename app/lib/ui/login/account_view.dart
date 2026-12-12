import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

import '../widgets.dart';

/// Icon used for the account's sign-in provider.
IconData _methodIcon(int method) {
  return switch (method) {
    2 => Icons.facebook,
    4 => Icons.g_mobiledata,
    7 => Icons.apple,
    1 => Icons.tag,
    _ => Icons.person_outline,
  };
}

/// Signed-in account overview with password, verification and session actions.
class AccountView extends StatelessWidget {
  const AccountView({
    super.key,
    required this.user,
    required this.loginMethod,
    required this.loginMethodName,
    required this.hasPassword,
    required this.emailVerified,
    required this.busy,
    required this.onOpenPasswordMode,
    required this.onResendVerification,
    required this.onLogout,
    required this.onDeleteAccount,
  });

  final AppUser? user;
  final int loginMethod;
  final String loginMethodName;
  final bool hasPassword;
  final bool emailVerified;
  final bool busy;
  final VoidCallback onOpenPasswordMode;
  final VoidCallback onResendVerification;
  final VoidCallback onLogout;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    // Local copy so the nullable field promotes inside the null check below.
    final localUser = user;
    final email = localUser?.email ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Center(child: AppAvatar(user: localUser, radius: 44)),
        const SizedBox(height: 14),
        Text(
          localUser?.displayName ?? 'Signed in',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (localUser != null)
          Text(
            '@${localUser.handle}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 6),
        Center(
          child: Chip(
            avatar: Icon(_methodIcon(loginMethod), size: 16),
            label: Text('Signed in with $loginMethodName'),
          ),
        ),
        const SizedBox(height: 24),
        if (email.isNotEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.email_outlined),
              title: Text(email),
              subtitle: Text(
                emailVerified ? 'Email verified' : 'Email not verified',
              ),
              trailing: emailVerified
                  ? const Icon(Icons.verified, color: Colors.green)
                  : null,
            ),
          ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.password),
                title: Text(hasPassword ? 'Change password' : 'Set password'),
                subtitle: Text(
                  hasPassword
                      ? 'Choose a new password for your account.'
                      : 'Add a password so you can sign in without '
                            '$loginMethodName.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: busy ? null : onOpenPasswordMode,
              ),
              if (email.isNotEmpty && !emailVerified)
                ListTile(
                  leading: const Icon(Icons.mark_email_unread_outlined),
                  title: const Text('Resend verification email'),
                  subtitle: Text('Send another link to $email.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy ? null : onResendVerification,
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: busy ? null : onLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
        ),
        const SizedBox(height: 10),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: busy ? null : onDeleteAccount,
          child: const Text('Delete account'),
        ),
        const SizedBox(height: 16),
        Text(
          'NeinGag is an unofficial client. Your credentials are sent directly '
          'to 9GAG\'s login endpoints.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
