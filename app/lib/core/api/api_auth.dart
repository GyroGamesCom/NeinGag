part of 'api.dart';

mixin ApiAuth on ApiBase {
  /// Classic 9GAG username/email + password login.
  Future<AuthSession> login(String loginName, String password) async {
    final data = await _post(
      'user-token/loginMethod/9gag/loginName',
      {
        'loginName': loginName.trim(),
        'password': ApiBase.md5Hex(password),
        'language': 'en',
      },
      withToken: false,
      retryOnUnauthorized: false,
    );
    final session = _sessionFrom(data);
    if (session.token.isEmpty) throw ApiException('Login failed');
    await _storeSession(session, loginMethod: 1);
    return session;
  }

  /// Email sign-up. After success the account also gets a 9GAG password, so
  /// the original app records it as a classic 9GAG login.
  Future<AuthSession> signUpWithEmail({
    required String email,
    required String fullName,
    required String password,
    bool ageVerified = true,
  }) async {
    final normalizedEmail = email.trim();
    final normalizedName = fullName.trim();
    final data = await _post(
      'user-token/loginMethod/email',
      {
        'email': normalizedEmail,
        'fullName': normalizedName,
        'password': password,
        'hash': ApiBase.emailSignupHash(normalizedEmail, normalizedName, password),
        'language': 'en',
        'ageVerified': ageVerified ? '1' : '0',
      },
      withToken: false,
      retryOnUnauthorized: false,
    );
    final session = _sessionFrom(data);
    if (session.token.isEmpty) throw ApiException('Sign up failed');
    await _storeSession(session, loginMethod: 1);
    return session;
  }

  /// Exchanges a Google/Facebook/Apple access token for a 9GAG session.
  Future<AuthSession> loginSocial(
    SocialProvider provider,
    String accessToken,
  ) async {
    final data = await _post(
      provider.apiPath,
      {'userAccessToken': accessToken, 'language': 'en'},
      withToken: false,
      retryOnUnauthorized: false,
    );
    final session = _sessionFrom(data);
    if (session.token.isEmpty) {
      throw ApiException('${provider.label} login failed');
    }
    await _storeSession(session, loginMethod: provider.loginMethod);
    return session;
  }

  Future<void> forgotPassword(String email) async {
    await _post(
      'user-forgot-password',
      {'email': email.trim()},
      withToken: false,
      retryOnUnauthorized: false,
    );
  }

  Future<void> changePassword(
    String oldPassword,
    String newPassword,
    String newPasswordRepeat,
  ) async {
    final data = await _post('user-change-password', {
      'oldPassword': oldPassword,
      'newPassword': newPassword,
      'newPasswordRepeat': newPasswordRepeat,
    });
    final results = data['results'];
    if (results is List && results.isNotEmpty) {
      final first = (results.first as Map?)?.cast<String, dynamic>();
      if (first != null && first['okay'] != true) {
        throw ApiException(
          first['message']?.toString() ?? 'Could not change password',
        );
      }
    }
  }

  /// Sets the first password on an account created with a social provider.
  Future<void> setPassword(String newPassword) async {
    await _post('user-password', {'newPassword': newPassword});
  }

  Future<void> resendVerification() async {
    await _post('account/resend-verification', {});
  }

  Future<void> deleteAccount(String password) async {
    await _post('user-delete-account', {'password': password});
  }
}
