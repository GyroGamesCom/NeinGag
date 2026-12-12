import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/core/social_auth.dart';
import 'package:neingag/models/models.dart';

void main() {
  group('password hashes match the original app', () {
    test('MD5 hex for classic 9GAG login', () {
      expect(Api.md5Hex('password'), '5f4dcc3b5aa765d61d8327deb882cf99');
      expect(Api.md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
    });

    test('SHA1 signup hash', () {
      expect(
        Api.emailSignupHash('a@b.com', 'Ann', 'secret'),
        '37477aca74565562954e4f43e01fcaf9532bff69',
      );
    });
  });

  group('original login method mapping', () {
    test('provider paths and ids match the 9GAG client', () {
      expect(SocialProvider.google.apiPath, 'user-token/loginMethod/google');
      expect(
        SocialProvider.facebook.apiPath,
        'user-token/loginMethod/facebook',
      );
      expect(SocialProvider.apple.apiPath, 'user-token/loginMethod/apple');
      expect(SocialProvider.google.loginMethod, 4);
      expect(SocialProvider.facebook.loginMethod, 2);
      expect(SocialProvider.apple.loginMethod, 7);
    });
  });

  group('social auth urls', () {
    test('Google uses the implicit token flow and 9GAG callback', () {
      final uri = SocialAuthConfig.authorizationUri(SocialProvider.google);
      expect(uri.host, 'accounts.google.com');
      expect(uri.queryParameters['client_id'], isNotEmpty);
      expect(uri.queryParameters['response_type'], 'token');
      expect(
        uri.queryParameters['redirect_uri'],
        'https://9gag.com/connect/google-callback',
      );
      expect(uri.queryParameters['scope'], contains('email'));
    });

    test('Facebook redirects to the 9GAG Facebook app', () {
      final uri = SocialAuthConfig.authorizationUri(SocialProvider.facebook);
      expect(uri.host, 'www.facebook.com');
      expect(uri.queryParameters['response_type'], 'token');
      expect(
        uri.queryParameters['redirect_uri'],
        'fb${SocialAuthConfig.facebookAppId}://authorize',
      );
    });

    test('Apple mirrors the original form_post flow', () {
      final uri = SocialAuthConfig.authorizationUri(SocialProvider.apple);
      expect(uri.host, 'appleid.apple.com');
      expect(uri.queryParameters['client_id'], 'com.9gag.service.applesignin');
      expect(uri.queryParameters['response_type'], 'code id_token');
      expect(uri.queryParameters['response_mode'], 'form_post');
      expect(
        uri.queryParameters['redirect_uri'],
        'https://9gag.com/connect/apple-callback',
      );
    });
  });

  group('social token parsing', () {
    test('reads a Google fragment token', () {
      expect(
        SocialAuthConfig.tokenFromUrl(
          SocialProvider.google,
          'https://9gag.com/connect/google-callback'
          '#access_token=abc123&token_type=Bearer',
        ),
        'abc123',
      );
    });

    test('reads a Facebook fragment token', () {
      expect(
        SocialAuthConfig.tokenFromUrl(
          SocialProvider.facebook,
          'fb${SocialAuthConfig.facebookAppId}://authorize'
          '#access_token=fb-token&expires_in=3600',
        ),
        'fb-token',
      );
    });

    test('reads an Apple callback token', () {
      expect(
        SocialAuthConfig.tokenFromUrl(
          SocialProvider.apple,
          'https://9gag.com/connect/apple-callback?access_token=apple-token',
        ),
        'apple-token',
      );
    });

    test('ignores an intermediate Apple callback', () {
      expect(
        SocialAuthConfig.tokenFromUrl(
          SocialProvider.apple,
          'https://9gag.com/connect/apple-callback',
        ),
        isNull,
      );
    });

    test('surfaces provider errors', () {
      expect(
        () => SocialAuthConfig.tokenFromUrl(
          SocialProvider.facebook,
          'fb${SocialAuthConfig.facebookAppId}://authorize?error=access_denied'
          '&error_description=Permissions+error',
        ),
        throwsA(
          isA<SocialAuthException>().having(
            (error) => error.message,
            'message',
            'Permissions error',
          ),
        ),
      );
    });
  });

  group('AppUser auth fields', () {
    test('parses email verification and password state', () {
      final user = AppUser.fromJson({
        'userId': '1',
        'accountId': '2',
        'loginName': 'tester',
        'email': 'tester@example.com',
        'hasPassword': 0,
        'isVerified': {'email': true, 'age': true},
      });
      expect(user.email, 'tester@example.com');
      expect(user.hasPassword, isFalse);
      expect(user.emailVerified, isTrue);
      expect(user.ageVerified, isTrue);
      expect(AppUser.fromJson(user.toJson()).hasPassword, isFalse);
      expect(AppUser.fromJson(user.toJson()).emailVerified, isTrue);
    });

    test('assumes a password for legacy users without the field', () {
      final user = AppUser.fromJson({'loginName': 'legacy'});
      expect(user.hasPassword, isTrue);
    });
  });
}
