import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/social_auth.dart';
import '../state/app_state.dart';
import 'login/account_view.dart';
import 'login/forms.dart';
import 'login/welcome_view.dart';
import 'login/widgets.dart';
import 'social_login_page.dart';

enum _AuthMode { welcome, login, signup, forgot, changePassword, setPassword }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.addAccount = false});

  /// Adds an account without signing out of the current one.
  ///
  /// The page keeps the regular welcome screen (so social sign-in stays
  /// available) but hides "Continue as guest".
  final bool addAccount;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _signupPassword = TextEditingController();
  final _signupRepeat = TextEditingController();
  final _forgotEmail = TextEditingController();
  final _oldPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _newPasswordRepeat = TextEditingController();

  _AuthMode _mode = _AuthMode.welcome;
  bool _busy = false;
  bool _showPassword = false;
  bool _ageConfirmed = false;
  bool _termsAccepted = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    _fullName.dispose();
    _email.dispose();
    _signupPassword.dispose();
    _signupRepeat.dispose();
    _forgotEmail.dispose();
    _oldPassword.dispose();
    _newPassword.dispose();
    _newPasswordRepeat.dispose();
    super.dispose();
  }

  bool _validEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());

  void _setError(String message) {
    setState(() => _error = message);
  }

  Future<bool> _run(
    Future<void> Function() action, {
    bool popOnSuccess = false,
    String? success,
  }) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    var ok = false;
    try {
      await action();
      ok = true;
      if (success != null && mounted) {
        setState(() => _info = success);
      }
      if (popOnSuccess && mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error
              .toString()
              .replaceFirst('Exception: ', '')
              .replaceFirst('ApiException: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return ok;
  }

  Future<void> _submitLogin() async {
    final name = _user.text.trim();
    final password = _password.text;
    if (name.isEmpty || password.isEmpty) {
      _setError('Enter your 9GAG username and password.');
      return;
    }
    final app = context.read<AppState>();
    await _run(() => app.login(name, password), popOnSuccess: true);
  }

  Future<void> _submitSignup() async {
    final fullName = _fullName.text.trim();
    final email = _email.text.trim();
    final password = _signupPassword.text;
    final repeat = _signupRepeat.text;
    if (fullName.isEmpty) {
      _setError('Enter your full name.');
      return;
    }
    if (!_validEmail(email)) {
      _setError('Enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      _setError('Choose a password with at least 6 characters.');
      return;
    }
    if (password != repeat) {
      _setError('The passwords do not match.');
      return;
    }
    if (!_ageConfirmed) {
      _setError('You must confirm that you are 13 or older to sign up.');
      return;
    }
    if (!_termsAccepted) {
      _setError('Please accept the Terms of Service and Privacy Policy.');
      return;
    }
    final app = context.read<AppState>();
    await _run(
      () => app.signUpWithEmail(
        email: email,
        fullName: fullName,
        password: password,
        ageVerified: true,
      ),
      popOnSuccess: true,
    );
  }

  Future<void> _submitForgot() async {
    final email = _forgotEmail.text.trim();
    if (!_validEmail(email)) {
      _setError('Enter the email address for your account.');
      return;
    }
    final app = context.read<AppState>();
    await _run(
      () => app.forgotPassword(email),
      success:
          'If an account exists for $email, a password reset link is on its way.',
    );
  }

  Future<void> _submitChangePassword() async {
    final oldPassword = _oldPassword.text;
    final newPassword = _newPassword.text;
    final repeat = _newPasswordRepeat.text;
    if (oldPassword.isEmpty) {
      _setError('Enter your current password.');
      return;
    }
    if (newPassword.length < 6) {
      _setError('Choose a new password with at least 6 characters.');
      return;
    }
    if (newPassword != repeat) {
      _setError('The new passwords do not match.');
      return;
    }
    final app = context.read<AppState>();
    final ok = await _run(
      () => app.changePassword(oldPassword, newPassword, repeat),
      success: 'Your password has been changed.',
    );
    if (ok && mounted) {
      _oldPassword.clear();
      _newPassword.clear();
      _newPasswordRepeat.clear();
      setState(() => _mode = _AuthMode.welcome);
    }
  }

  Future<void> _submitSetPassword() async {
    final newPassword = _newPassword.text;
    final repeat = _newPasswordRepeat.text;
    if (newPassword.length < 6) {
      _setError('Choose a password with at least 6 characters.');
      return;
    }
    if (newPassword != repeat) {
      _setError('The passwords do not match.');
      return;
    }
    final app = context.read<AppState>();
    final ok = await _run(
      () => app.setPassword(newPassword),
      success: 'Your password has been set. You can now sign in with it.',
    );
    if (ok && mounted) {
      _newPassword.clear();
      _newPasswordRepeat.clear();
      setState(() => _mode = _AuthMode.welcome);
    }
  }

  Future<void> _socialLogin(SocialProvider provider) async {
    if (!provider.isSupported) {
      _setError(
        '${provider.label} sign-in needs a platform WebView. Use your 9GAG '
        'account, email sign-up or guest mode on this platform.',
      );
      return;
    }
    final token = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => SocialLoginPage(provider: provider)),
    );
    if (!mounted || token == null || token.isEmpty) return;
    final app = context.read<AppState>();
    await _run(() => app.loginWithSocial(provider, token), popOnSuccess: true);
  }

  Future<void> _resendVerification() async {
    final app = context.read<AppState>();
    await _run(
      app.resendVerification,
      success: 'Verification email sent. Check your inbox.',
    );
  }

  Future<void> _logout() async {
    final app = context.read<AppState>();
    await _run(app.logout, popOnSuccess: true);
  }

  Future<void> _deleteAccount() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'This permanently deletes your 9GAG account, posts and comments. '
              'This cannot be undone.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'If you signed up with Google, Facebook or Apple, set a '
              'password first.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || password == null) return;
    if (password.isEmpty) {
      _setError('Enter your password to delete the account.');
      return;
    }
    final app = context.read<AppState>();
    final ok = await _run(() => app.deleteAccount(password));
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your account has been deleted.')),
      );
      Navigator.of(context).pop();
    }
  }

  String get _title {
    if (widget.addAccount) {
      return switch (_mode) {
        _AuthMode.welcome || _AuthMode.login => 'Add account',
        _AuthMode.signup => 'Create account',
        _AuthMode.forgot => 'Forgot password',
        _AuthMode.changePassword || _AuthMode.setPassword => 'Account',
      };
    }
    return switch (_mode) {
      _AuthMode.welcome => 'Account',
      _AuthMode.login => 'Log in with 9GAG',
      _AuthMode.signup => 'Create account',
      _AuthMode.forgot => 'Forgot password',
      _AuthMode.changePassword => 'Change password',
      _AuthMode.setPassword => 'Set password',
    };
  }

  void _openMode(_AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _info = null;
    });
  }

  void _goBack() {
    if (widget.addAccount) {
      if (_mode == _AuthMode.welcome) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _mode = _AuthMode.welcome;
        _error = null;
        _info = null;
      });
      return;
    }
    if (_mode == _AuthMode.changePassword || _mode == _AuthMode.setPassword) {
      setState(() {
        _mode = _AuthMode.welcome;
        _error = null;
        _info = null;
      });
      return;
    }
    if (_mode != _AuthMode.welcome) {
      setState(() {
        _mode = _AuthMode.welcome;
        _error = null;
        _info = null;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final passwordMode =
        _mode == _AuthMode.changePassword || _mode == _AuthMode.setPassword;
    final accountMode = app.isLoggedIn && !passwordMode && !widget.addAccount;
    final passwordView = app.isLoggedIn && passwordMode;
    final welcomeFallback = !app.isLoggedIn && passwordMode;
    return Scaffold(
      appBar: AppBar(
        title: Text(accountMode || welcomeFallback ? 'Account' : _title),
        leading: IconButton(
          icon: Icon(
            _mode == _AuthMode.welcome || accountMode || welcomeFallback
                ? Icons.close
                : Icons.arrow_back,
          ),
          tooltip: _mode == _AuthMode.welcome || accountMode || welcomeFallback
              ? 'Close'
              : 'Back',
          onPressed: _goBack,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
        children: [
          if (_error != null) Notice.error(_error!),
          if (_info != null) Notice.info(_info!),
          if (accountMode)
            AccountView(
              user: app.user,
              loginMethod: app.api.loginMethod,
              loginMethodName: app.loginMethodName,
              hasPassword: app.hasPassword,
              emailVerified: app.emailVerified,
              busy: _busy,
              onOpenPasswordMode: () => _openMode(
                app.hasPassword
                    ? _AuthMode.changePassword
                    : _AuthMode.setPassword,
              ),
              onResendVerification: _resendVerification,
              onLogout: _logout,
              onDeleteAccount: _deleteAccount,
            )
          else if (passwordView)
            _mode == _AuthMode.changePassword
                ? ChangePasswordForm(
                    oldPasswordController: _oldPassword,
                    newPasswordController: _newPassword,
                    repeatPasswordController: _newPasswordRepeat,
                    handle: app.user?.handle ?? 'your account',
                    busy: _busy,
                    onSubmit: _submitChangePassword,
                  )
                : SetPasswordForm(
                    newPasswordController: _newPassword,
                    repeatPasswordController: _newPasswordRepeat,
                    loginMethodName: app.loginMethodName,
                    busy: _busy,
                    onSubmit: _submitSetPassword,
                  )
          else if (welcomeFallback)
            WelcomeView(
              busy: _busy,
              onSocialLogin: _socialLogin,
              onOpenLogin: () => _openMode(_AuthMode.login),
              onOpenSignup: () => _openMode(_AuthMode.signup),
              onContinueAsGuest: () =>
                  _run(app.refreshGuest, popOnSuccess: true),
            )
          else
            _loggedOutView(app),
        ],
      ),
    );
  }

  Widget _loggedOutView(AppState app) {
    return switch (_mode) {
      _AuthMode.welcome => WelcomeView(
        busy: _busy,
        onSocialLogin: _socialLogin,
        onOpenLogin: () => _openMode(_AuthMode.login),
        onOpenSignup: () => _openMode(_AuthMode.signup),
        onContinueAsGuest: () => _run(app.refreshGuest, popOnSuccess: true),
        showGuest: !widget.addAccount,
        addingAccount: widget.addAccount,
      ),
      _AuthMode.login => LoginForm(
        userController: _user,
        passwordController: _password,
        showPassword: _showPassword,
        busy: _busy,
        onToggleShowPassword: () =>
            setState(() => _showPassword = !_showPassword),
        onSubmit: _submitLogin,
        onOpenForgot: () {
          setState(() {
            _mode = _AuthMode.forgot;
            _forgotEmail.text = _user.text.contains('@')
                ? _user.text.trim()
                : '';
            _error = null;
            _info = null;
          });
        },
        onOpenSignup: () => _openMode(_AuthMode.signup),
      ),
      _AuthMode.signup => SignupForm(
        fullNameController: _fullName,
        emailController: _email,
        passwordController: _signupPassword,
        repeatController: _signupRepeat,
        showPassword: _showPassword,
        ageConfirmed: _ageConfirmed,
        termsAccepted: _termsAccepted,
        busy: _busy,
        onToggleShowPassword: () =>
            setState(() => _showPassword = !_showPassword),
        onAgeConfirmedChanged: (v) => setState(() => _ageConfirmed = v),
        onTermsAcceptedChanged: (v) => setState(() => _termsAccepted = v),
        onSubmit: _submitSignup,
        onOpenLogin: () => _openMode(_AuthMode.login),
      ),
      _AuthMode.forgot => ForgotPasswordForm(
        emailController: _forgotEmail,
        busy: _busy,
        showOpenEmailButton: _info != null,
        onSubmit: _submitForgot,
        onOpenLogin: () => _openMode(_AuthMode.login),
      ),
      _AuthMode.changePassword || _AuthMode.setPassword => WelcomeView(
        busy: _busy,
        onSocialLogin: _socialLogin,
        onOpenLogin: () => _openMode(_AuthMode.login),
        onOpenSignup: () => _openMode(_AuthMode.signup),
        onContinueAsGuest: () => _run(app.refreshGuest, popOnSuccess: true),
      ),
    };
  }
}
