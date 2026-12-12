import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Password reset request form.
class ForgotPasswordForm extends StatelessWidget {
  const ForgotPasswordForm({
    super.key,
    required this.emailController,
    required this.busy,
    required this.showOpenEmailButton,
    required this.onSubmit,
    required this.onOpenLogin,
  });

  final TextEditingController emailController;
  final bool busy;
  final bool showOpenEmailButton;
  final VoidCallback onSubmit;
  final VoidCallback onOpenLogin;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Reset your password',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'Enter the email address you used for 9GAG. We will send you a link '
          'to choose a new password.',
        ),
        const SizedBox(height: 24),
        TextField(
          controller: emailController,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) => onSubmit(),
          decoration: const InputDecoration(
            labelText: 'Email',
            prefixIcon: Icon(Icons.email_outlined),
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
              : const Text('Send reset link'),
        ),
        if (showOpenEmailButton) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final uri = Uri.parse('mailto:');
              if (!await launchUrl(uri) && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not open an email app.')),
                );
              }
            },
            icon: const Icon(Icons.mail_outline),
            label: const Text('Open email app'),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy ? null : onOpenLogin,
          child: const Text('Back to log in'),
        ),
      ],
    );
  }
}
