import 'package:flutter/material.dart';

/// Username/password sign-in form.
class LoginForm extends StatelessWidget {
  const LoginForm({
    super.key,
    required this.userController,
    required this.passwordController,
    required this.showPassword,
    required this.busy,
    required this.onToggleShowPassword,
    required this.onSubmit,
    required this.onOpenForgot,
    required this.onOpenSignup,
  });

  final TextEditingController userController;
  final TextEditingController passwordController;
  final bool showPassword;
  final bool busy;
  final VoidCallback onToggleShowPassword;
  final VoidCallback onSubmit;
  final VoidCallback onOpenForgot;
  final VoidCallback onOpenSignup;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Log in with 9GAG',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text('Use your 9GAG username or email address.'),
        const SizedBox(height: 24),
        TextField(
          controller: userController,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Username or email',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: passwordController,
          obscureText: !showPassword,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => onSubmit(),
          decoration: InputDecoration(
            labelText: 'Password',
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
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: busy ? null : onOpenForgot,
            child: const Text('Forgot password?'),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: busy ? null : onSubmit,
          child: busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Log in'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy ? null : onOpenSignup,
          child: const Text('New to 9GAG? Create an account'),
        ),
      ],
    );
  }
}
