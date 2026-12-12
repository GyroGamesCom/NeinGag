import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/models/models.dart';

void main() {
  test('parses public profile fields from a 9GAG user payload', () {
    final user = AppUser.fromJson({
      'userId': '55360986',
      'accountId': '55915002',
      'loginName': 'christi_an',
      'fullName': 'christi an',
      'avatarUrlLarge': 'https://example.com/avatar_large.jpg',
      'about': 'Hello there',
      'emojiStatus': 'AFK',
      'creationTs': 1586364416,
      'isVerifiedAccount': 1,
      'isActivePro': 1,
      'isActiveProPlus': 0,
    });

    expect(user.userId, '55360986');
    expect(user.accountId, '55915002');
    expect(user.handle, 'christi_an');
    expect(user.displayName, 'christi an');
    expect(user.avatarUrl, 'https://example.com/avatar_large.jpg');
    expect(user.about, 'Hello there');
    expect(user.emojiStatus, 'AFK');
    expect(user.isVerified, isTrue);
    expect(user.isPro, isTrue);
    expect(user.isProPlus, isFalse);
    expect(user.accountAgeDays, greaterThan(0));
    expect(user.hasProfile, isTrue);
  });

  test('uses display name fallback and parses comment user shape', () {
    final user = AppUser.fromJson({
      'accountId': '28408812',
      'displayName': 'azzael321',
      'avatarUrl': 'https://example.com/a.jpg',
      'isActivePro': false,
      'isVerifiedAccount': false,
    });

    expect(user.handle, 'azzael321');
    expect(user.displayName, 'azzael321');
    expect(user.accountAgeDays, 0);
    expect(user.isPro, isFalse);
    expect(user.isVerified, isFalse);
    expect(user.hasProfile, isTrue);
  });

  test('users without ids cannot open a profile', () {
    expect(const AppUser().hasProfile, isFalse);
    expect(const AppUser(loginName: 'someone').hasProfile, isFalse);
  });

  test('parses and serialises account content preferences', () {
    final user = AppUser.fromJson({
      'userId': '1',
      'accountId': '2',
      'loginName': 'someone',
      'safeMode': 1,
      'offensiveMode': 1,
    });

    expect(user.safeMode, isTrue);
    expect(user.offensiveMode, isTrue);

    final json = user.toJson();
    expect(json['safeMode'], 1);
    expect(json['offensiveMode'], 1);

    final roundTrip = AppUser.fromJson(json);
    expect(roundTrip.safeMode, isTrue);
    expect(roundTrip.offensiveMode, isTrue);
  });

  test('copyWith updates only the requested preference', () {
    const user = AppUser(loginName: 'someone', safeMode: true);
    final updated = user.copyWith(offensiveMode: true);

    expect(updated.safeMode, isTrue);
    expect(updated.offensiveMode, isTrue);
    expect(updated.handle, 'someone');
  });
}
