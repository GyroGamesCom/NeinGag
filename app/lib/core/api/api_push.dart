part of 'api.dart';

mixin ApiPush on ApiBase {
  static const _notifBase = 'https://notif.9gag.com/v1/read-state.json';

  /// Notification list (`GET /v2/user-notifications`).
  ///
  /// The endpoint pages with `refKey`/`nextKey`; an empty key asks for the
  /// first page. Only users with a real 9GAG session receive items.
  Future<NotificationsPageData> notifications({String? nextKey}) async {
    final data = await _get(
      'user-notifications',
      query: {
        'locale': 'en',
        'refKey': nextKey ?? '',
        'entryTypes':
            'gag,comment,upvote,downvote,mention,pro,streak,achievement',
      },
    );
    return NotificationsPageData.fromData(data);
  }

  /// Unread badge count from the notification service
  /// (`GET https://notif.9gag.com/v1/read-state.json`).
  ///
  /// The request reuses the `readStateParams` stored at login as its query
  /// string, exactly like the original app.
  Future<int> notificationUnreadCount() async {
    final params = _notifParams();
    if (params.isEmpty) return 0;
    final body = await _get(
      'read-state.json',
      absoluteUrl: '$_notifBase?$params&pretty=0',
    );
    final payload = (body['payload'] as Map?)?.cast<String, dynamic>() ?? body;
    final count = (payload['unreadCount'] as num?)?.toInt() ?? 0;
    return count < 0 ? 0 : count;
  }

  /// Marks the notification-service read state as seen. The original app does
  /// this when the notification screen opens, which clears the bell badge.
  Future<void> markNotificationsSeen() async {
    final form = _notifForm();
    if (form.isEmpty) return;
    form['pretty'] = '0';
    await _post('read-state.json', form, absoluteUrl: _notifBase);
  }

  /// Marks single notifications as read (`user-notifications-item-read-state`).
  ///
  /// The API takes two parallel comma-separated lists: item ids and their new
  /// states (1 = read).
  Future<void> markNotificationItemsRead(Iterable<String> ids) async {
    final keys = ids
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (keys.isEmpty) return;
    await _post('user-notifications-item-read-state', {
      'itemKeys': keys.join(','),
      'states': List.filled(keys.length, '1').join(','),
    });
  }

  /// Marks every notification as read; this backs the "Read all" action.
  Future<void> markAllNotificationItemsRead() async {
    await _post('user-notifications-item-read-state', {});
  }

  /// The `noti_auth` preference holds the raw query string returned by the
  /// login response (`appId=…&userId=…&signature=…`).
  String _notifParams() {
    var params = notiAuth.trim();
    if (params.startsWith('?')) params = params.substring(1);
    return params;
  }

  Map<String, dynamic> _notifForm() {
    final form = <String, dynamic>{};
    for (final pair in _notifParams().split('&')) {
      final separator = pair.indexOf('=');
      if (separator <= 0) continue;
      form[pair.substring(0, separator)] = pair.substring(separator + 1);
    }
    return form;
  }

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
