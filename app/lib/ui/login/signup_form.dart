import 'package:flutter/material.dart';

import 'widgets.dart';

/// Email sign-up form with age and terms confirmation.
class SignupForm extends StatelessWidget {
  const SignupForm({
    super.key,
    required this.fullNameController,
    required this.emailController,
    required this.passwordController,
    required this.repeatController,
    required this.showPassword,
    required this.ageConfirmed,
    required this.termsAccepted,
    required this.busy,
    required this.onToggleShowPassword,
    required this.onAgeConfirmedChanged,
    required this.onTermsAcceptedChanged,
    required this.onSubmit,
    required this.onOpenLogin,
  });

  final TextEditingController fullNameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController repeatController;
  final bool showPassword;
  final bool ageConfirmed;
  final bool termsAccepted;
  final bool busy;
  final VoidCallback onToggleShowPassword;
  final ValueChanged<bool> onAgeConfirmedChanged;
  final ValueChanged<bool> onTermsAcceptedChanged;
  final VoidCallback onSubmit;
  final VoidCallback onOpenLogin;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Create your account',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'Sign up with your email address. You can add a profile picture and '
          'edit your details later.',
        ),
        const SizedBox(height: 24),
        TextField(
          controller: fullNameController,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          decoration: const InputDecoration(
            labelText: 'Full name',
            prefixIcon: Icon(Icons.badge_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: emailController,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(
            labelText: 'Email',
            prefixIcon: Icon(Icons.email_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: passwordController,
          obscureText: !showPassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'Password',
            helperText: 'At least 6 characters.',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: showPassword ? 'Hide password' : 'Show password',
              icon: Icon(
                showPassword ? Icons.visibility_off : Icons.visibility,
              ),
              onPressed: onToggleShowPassword,
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: repeatController,
          obscureText: !showPassword,
          onSubmitted: (_) => onSubmit(),
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Confirm password',
            prefixIcon: Icon(Icons.lock_outline),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: ageConfirmed,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('I confirm that I am 13 years of age or older.'),
          onChanged: (value) => onAgeConfirmedChanged(value ?? false),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: termsAccepted,
              onChanged: (value) => onTermsAcceptedChanged(value ?? false),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('I agree to the '),
                    TextLink(
                      text: 'Terms of Service',
                      url: 'https://9gag.com/tos',
                    ),
                    const Text(' and '),
                    TextLink(
                      text: 'Privacy Policy',
                      url: 'https://9gag.com/privacy',
                    ),
                    const Text('.'),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: busy ? null : onSubmit,
          child: busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Sign up'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy ? null : onOpenLogin,
          child: const Text('Already have an account? Log in'),
        ),
      ],
    );
  }
}
