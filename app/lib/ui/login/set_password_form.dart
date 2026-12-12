import 'package:flutter/material.dart';

/// Form that adds a password to an account created through a social provider.
class SetPasswordForm extends StatelessWidget {
  const SetPasswordForm({
    super.key,
    required this.newPasswordController,
    required this.repeatPasswordController,
    required this.loginMethodName,
    required this.busy,
    required this.onSubmit,
  });

  final TextEditingController newPasswordController;
  final TextEditingController repeatPasswordController;
  final String loginMethodName;
  final bool busy;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Set a password',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Your account currently signs in with $loginMethodName. Add a '
          'password so you can also log in with your 9GAG username.',
        ),
        const SizedBox(height: 24),
        TextField(
          controller: newPasswordController,
          obscureText: true,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'New password',
            helperText: 'At least 6 characters.',
            prefixIcon: Icon(Icons.lock_outline),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: repeatPasswordController,
          obscureText: true,
          onSubmitted: (_) => onSubmit(),
          decoration: const InputDecoration(
            labelText: 'Repeat password',
            prefixIcon: Icon(Icons.lock_outline),
            border: OutlineInputBorder(),
          ),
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
              : const Text('Set password'),
        ),
      ],
    );
  }
}
