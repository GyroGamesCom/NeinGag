part of 'api.dart';

mixin ApiUsers on ApiBase {
  /// Loads the signed-in account and refreshes the cached user.
  Future<AppUser?> refreshSelfProfile() async {
    final version = _sessionVersion;
    final data = await _get('user-profile');
    final userJson = (data['user'] as Map?)?.cast<String, dynamic>() ?? data;
    final updated = AppUser.fromJson(userJson);
    if (updated.loginName.isEmpty) return user;
    // A login switch or renewal finished while this profile was loading; the
    // response belongs to the previous session and must not replace it.
    if (version != _sessionVersion) return user;
    user = updated;
    await prefs.setString('user', jsonEncode(updated.toJson()));
    return updated;
  }

  /// Updates the account content preferences through `POST /v2/settings`.
  ///
  /// The original app sends the whole profile for the safe-mode toggle and a
  /// single `offensiveMode` field for the offensive-comment toggle; the API
  /// accepts partial form payloads, so only changed fields are sent here.
  Future<void> updateContentSettings({
    bool? safeMode,
    bool? hideOffensiveComments,
  }) async {
    final form = <String, String>{};
    if (safeMode != null) form['safeMode'] = safeMode ? '1' : '0';
    if (hideOffensiveComments != null) {
      form['offensiveMode'] = hideOffensiveComments ? '1' : '0';
    }
    if (form.isEmpty) return;
    await _post('settings', form);
  }

  /// Replaces the cached profile without another network round trip.
  Future<void> updateCachedUser(AppUser value) async {
    user = value;
    await prefs.setString('user', jsonEncode(value.toJson()));
  }

  Future<Map<String, dynamic>> selfProfile() => _get('user-profile');

  /// Fetches another user's profile. The API accepts one identifier at a time;
  /// accountId also works for guests, while userId only resolves for a
  /// logged-in caller.
  Future<AppUser?> userProfile({
    String accountId = '',
    String userId = '',
    String loginName = '',
  }) async {
    final attempts = <Map<String, dynamic>>[
      if (accountId.isNotEmpty) {'accountId': accountId},
      if (loginName.isNotEmpty) {'loginName': loginName},
      if (userId.isNotEmpty) {'userId': userId},
    ];
    if (attempts.isEmpty) return null;
    Object? lastError;
    for (final query in attempts) {
      try {
        final data = await _get('user-profile', query: query);
        final userJson = data['user'];
        final user = userJson is Map
            ? AppUser.fromJson(userJson.cast<String, dynamic>())
            : AppUser.fromJson(data);
        if (user.userId.isNotEmpty || user.accountId.isNotEmpty) return user;
      } catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) throw lastError;
    return null;
  }

  /// Titles/words hidden from post titles. The original app calls this its
  /// "mute list" and stores it as one comma-separated form field.
  Future<List<String>> blockedTitles() async {
    final data = await _get('user-mute-list');
    return _stringList(data['list']);
  }

  Future<List<String>> addBlockedTitles(List<String> titles) async {
    final data = await _post('user-mute-list', {'value': titles.join(',')});
    return _stringList(data['list']);
  }

  Future<List<String>> removeBlockedTitle(String title) async {
    final data = await _delete('user-mute-list', {'value': title});
    return _stringList(data['list']);
  }

  /// Tags hidden from feeds. The original app posts the complete list as a
  /// JSON body and deletes one tag at a time via the `value` query parameter.
  Future<List<String>> blockedTags() async {
    final data = await _get('block-tag');
    return _stringList(data['list']);
  }

  Future<List<String>> addBlockedTags(List<String> tags) async {
    final data = await _postJson('block-tag', {'value': tags});
    return _stringList(data['list']);
  }

  Future<List<String>> removeBlockedTag(String tag) async {
    final data = await _delete('block-tag', {'value': tag});
    return _stringList(data['list']);
  }

  /// Fetches every blocked user, following the `fromIndex`/`itemCount`
  /// pagination used by `user-block`.
  Future<List<AppUser>> blockedUsers({int pageSize = 50}) async {
    final users = <AppUser>[];
    final seen = <String>{};
    var fromIndex = 0;
    for (var page = 0; page < 20; page++) {
      final data = await _get(
        'user-block',
        query: {'fromIndex': fromIndex, 'itemCount': pageSize},
      );
      final raw = data['users'];
      if (raw is List) {
        for (final item in raw) {
          if (item is! Map) continue;
          final user = AppUser.fromJson(item.cast<String, dynamic>());
          final key = user.accountId.isNotEmpty ? user.accountId : user.userId;
          if (key.isEmpty) {
            users.add(user);
          } else if (seen.add(key)) {
            users.add(user);
          }
        }
      }
      final didEnd = (data['didEndOfList'] as num?)?.toInt() == 1;
      if (didEnd || raw is! List || raw.isEmpty) break;
      fromIndex += raw.length;
    }
    return users;
  }

  Future<void> unblockUser(String accountId) async {
    await _delete('user-block/accountId', {'accountId': accountId});
  }
}
