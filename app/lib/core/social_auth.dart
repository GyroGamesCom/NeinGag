import 'dart:io';

import 'log.dart';

/// A third-party account that can be exchanged for a 9GAG session through
/// `/v2/user-token/loginMethod/{provider}`.
enum SocialProvider { google, facebook, apple }

extension SocialProviderInfo on SocialProvider {
  String get label => switch (this) {
    SocialProvider.google => 'Google',
    SocialProvider.facebook => 'Facebook',
    SocialProvider.apple => 'Apple',
  };

  /// Path of the 9GAG login endpoint, relative to https://api.9gag.com/v2/.
  String get apiPath => switch (this) {
    SocialProvider.google => 'user-token/loginMethod/google',
    SocialProvider.facebook => 'user-token/loginMethod/facebook',
    SocialProvider.apple => 'user-token/loginMethod/apple',
  };

  /// Numeric login-method id used by the original app's `login_method` pref.
  int get loginMethod => switch (this) {
    SocialProvider.google => 4,
    SocialProvider.facebook => 2,
    SocialProvider.apple => 7,
  };

  /// OAuth uses the platform WebView on Android, iOS and macOS.
  bool get isSupported =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
}

/// Public OAuth client ids used by 9GAG's own clients.
///
/// They can be overridden at build time when the defaults ever stop working:
///
/// ```
/// flutter run \
///   --dart-define=MYGAG_GOOGLE_CLIENT_ID=... \
///   --dart-define=MYGAG_FACEBOOK_APP_ID=... \
///   --dart-define=MYGAG_APPLE_CLIENT_ID=...
/// ```
class SocialAuthConfig {
  static const googleClientId = String.fromEnvironment(
    'MYGAG_GOOGLE_CLIENT_ID',
    defaultValue: '489167509892.apps.googleusercontent.com',
  );
  static const googleRedirectUri = String.fromEnvironment(
    'MYGAG_GOOGLE_REDIRECT_URI',
    defaultValue: 'https://9gag.com/connect/google-callback',
  );
  static const facebookAppId = String.fromEnvironment(
    'MYGAG_FACEBOOK_APP_ID',
    defaultValue: '111569915535689',
  );
  static const appleClientId = String.fromEnvironment(
    'MYGAG_APPLE_CLIENT_ID',
    defaultValue: 'com.9gag.service.applesignin',
  );
  static const appleRedirectUri = String.fromEnvironment(
    'MYGAG_APPLE_REDIRECT_URI',
    defaultValue: 'https://9gag.com/connect/apple-callback',
  );

  static String get facebookRedirectUri => 'fb$facebookAppId://authorize';

  /// 9gag.com uses the app user agent to decide whether the Apple callback
  /// should return an app access token instead of a web session.
  static String userAgent(SocialProvider provider) {
    if (provider == SocialProvider.apple) {
      return '9GAG/80300700 (Google Pixel 8;Android 14)';
    }
    if (Platform.isIOS) {
      return 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 '
          'Mobile/15E148 Safari/604.1';
    }
    if (Platform.isMacOS) {
      return 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 '
          'Safari/605.1.15';
    }
    return 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';
  }

  /// The page the in-app browser should open for [provider].
  ///
  /// Google and Facebook use the implicit token flow through 9GAG's public
  /// OAuth clients. Apple mirrors the original app: the 9gag.com callback
  /// exchanges the Apple authorization code and forwards an `access_token`
  /// that is accepted by `/user-token/loginMethod/apple`.
  static Uri authorizationUri(SocialProvider provider) {
    return switch (provider) {
      SocialProvider.google => Uri.https(
        'accounts.google.com',
        '/o/oauth2/v2/auth',
        {
          'client_id': googleClientId,
          'redirect_uri': googleRedirectUri,
          'response_type': 'token',
          'scope': 'openid email profile',
          'prompt': 'select_account',
        },
      ),
      SocialProvider.facebook => Uri.https(
        'www.facebook.com',
        '/v18.0/dialog/oauth',
        {
          'client_id': facebookAppId,
          'redirect_uri': facebookRedirectUri,
          'response_type': 'token',
          'scope': 'email',
          'display': 'touch',
        },
      ),
      SocialProvider.apple => Uri.https(
        'appleid.apple.com',
        '/auth/authorize',
        {
          'client_id': appleClientId,
          'response_type': 'code id_token',
          'redirect_uri': appleRedirectUri,
          'scope': 'email name',
          'state': 'android',
          'response_mode': 'form_post',
        },
      ),
    };
  }

  /// Whether [url] is where the provider sends the browser back with the
  /// result. The OAuth result is inspected before the WebView navigates.
  static bool isResultUrl(SocialProvider provider, String url) {
    return switch (provider) {
      SocialProvider.google =>
        url.startsWith(googleRedirectUri) || _containsToken(url),
      SocialProvider.facebook =>
        url.startsWith(facebookRedirectUri) || _containsToken(url),
      SocialProvider.apple =>
        url.startsWith(appleRedirectUri) || _containsToken(url),
    };
  }

  static bool _containsToken(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final params = _parameters(uri);
    return params.containsKey('access_token') ||
        params.containsKey('id_token') ||
        params.containsKey('code') ||
        params.containsKey('error');
  }

  /// Extracts the access token from a provider redirect URL.
  ///
  /// Returns null when the URL is an intermediate callback (for example the
  /// form_post request to 9gag.com) that does not carry a token yet.
  /// Throws [SocialAuthException] when the provider reported an error.
  static String? tokenFromUrl(SocialProvider provider, String url) {
    if (!isResultUrl(provider, url)) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final params = _parameters(uri);

    final error = params['error'];
    if (error != null && error.isNotEmpty) {
      final description =
          params['error_description'] ??
          params['error_message'] ??
          params['error_reason'];
      throw SocialAuthException(
        description == null || description.isEmpty
            ? '${provider.label} sign-in was cancelled or rejected.'
            : description.replaceAll('+', ' '),
      );
    }

    // Google and Facebook return access tokens; Apple's 9gag.com callback
    // forwards an access token too. An id_token is accepted as a fallback for
    // providers that only return OpenID credentials.
    final token =
        params['access_token'] ?? params['id_token'] ?? params['code'] ?? '';
    if (token.isEmpty) return null;
    return token;
  }

  static Map<String, String> _parameters(Uri uri) {
    final params = <String, String>{...uri.queryParameters};
    final fragment = uri.fragment;
    if (fragment.isNotEmpty) {
      final value = fragment.startsWith('?') ? fragment.substring(1) : fragment;
      try {
        params.addAll(Uri.splitQueryString(value));
      } catch (e) {
        // A malformed fragment should not crash the login flow.
        logError('Failed to parse OAuth redirect params: $e');
      }
    }
    return params;
  }
}

class SocialAuthException implements Exception {
  final String message;
  const SocialAuthException(this.message);
  @override
  String toString() => message;
}
