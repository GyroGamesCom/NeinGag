part of 'api.dart';

mixin ApiPush on ApiBase {
  Future<Map<String, dynamic>> notifications() => _get(
    'user-notifications',
    query: {
      'locale': 'en',
      'refKey': '',
      'entryTypes':
          'gag,comment,upvote,downvote,mention,pro,streak,achievement',
    },
  );

  /// Per-type push-notification preferences stored on the 9GAG account.
  Future<UserPushSettings> userPushSettings({String locale = 'en_US'}) async {
    final data = await _get('user-push-settings/locale/$locale');
    return UserPushSettings.fromData(data);
  }

  /// Saves the complete per-type push map, matching the original app's
  /// `POST /v2/user-push-settings-update` form payload.
  Future<void> updateUserPushSettings(Map<String, int> settings) async {
    if (settings.isEmpty) return;
    await _post('user-push-settings-update', {
      for (final entry in settings.entries) entry.key: entry.value,
    });
  }
}
