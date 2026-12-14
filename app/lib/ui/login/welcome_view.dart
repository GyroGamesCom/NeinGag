import 'package:flutter/material.dart';

import 'package:neingag/core/social_auth.dart';

import 'widgets.dart';

/// The logged-out landing view: social sign-in options, email sign-up and
/// guest mode.
class WelcomeView extends StatelessWidget {
  const WelcomeView({
    super.key,
    required this.busy,
    required this.onSocialLogin,
    required this.onOpenLogin,
    required this.onOpenSignup,
    required this.onContinueAsGuest,
    this.showGuest = true,
    this.addingAccount = false,
  });

  final bool busy;
  final ValueChanged<SocialProvider> onSocialLogin;
  final VoidCallback onOpenLogin;
  final VoidCallback onOpenSignup;
  final VoidCallback onContinueAsGuest;

  /// Hidden when the page is adding an account to an existing session, where
  /// a guest option would be confusing.
  final bool showGuest;

  /// Swaps the welcome copy for "add another account" wording.
  final bool addingAccount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(
          addingAccount ? 'Add another account' : 'Welcome to 9GAG',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          addingAccount
              ? 'Sign in with a different account. Your current account stays '
                    'signed in and can be switched back to at any time.'
              : 'Log in to vote, comment, save posts and follow your favorite '
                    'creators.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 28),
        ProviderButton(
          label: 'Continue with Google',
          icon: const GoogleMark(),
          onPressed: busy ? null : () => onSocialLogin(SocialProvider.google),
        ),
        const SizedBox(height: 10),
        ProviderButton(
          label: 'Continue with Facebook',
          icon: const Icon(Icons.facebook, color: Color(0xFF1877F2), size: 22),
          onPressed: busy ? null : () => onSocialLogin(SocialProvider.facebook),
        ),
        const SizedBox(height: 10),
        ProviderButton(
          label: 'Continue with Apple',
          icon: const Icon(Icons.apple, size: 22),
          onPressed: busy ? null : () => onSocialLogin(SocialProvider.apple),
        ),
        const SizedBox(height: 24),
        LabeledDivider(label: 'or'),
        const SizedBox(height: 24),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: const Color(0xFFD32F2F),
            foregroundColor: Colors.white,
          ),
          icon: const NineGagMark(),
          label: const Text('Log in with 9GAG'),
          onPressed: busy ? null : onOpenLogin,
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          onPressed: busy ? null : onOpenSignup,
          child: const Text('Create an account with email'),
        ),
        const SizedBox(height: 18),
        if (showGuest)
          TextButton(
            onPressed: busy ? null : onContinueAsGuest,
            child: const Text('Continue as guest'),
          ),
        const SizedBox(height: 8),
        Text(
          '9GAG accounts are created on 9gag.com. This unofficial client only '
          'talks to 9GAG\'s own login endpoints.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
