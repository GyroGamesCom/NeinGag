import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'api/api.dart';
import 'log.dart';

/// A login remembered by the account switcher.
///
/// [session] holds everything needed to become that account again: the user
/// token, the cached profile and the comment/notification auth hashes. The
/// token renews through the regular API retry when it is needed, so an old
/// entry stays usable as long as 9GAG accepts the renewal.
class SavedAccount {
  SavedAccount({
    required this.session,
    required this.loginMethod,
    required this.lastUsed,
  });

  final AuthSession session;
  final int loginMethod;

  /// Milliseconds since epoch of the last time this account was active.
  final int lastUsed;

  AppUser? get user => session.user;
  bool get isValid {
    final current = user;
    return session.token.isNotEmpty && current != null && !current.isGuest;
  }

  String get handle => user?.handle ?? 'account';

  /// Stable identity of the account, independent of the token, so a renewed
  /// token replaces the previous entry instead of adding a duplicate.
  String get id => idForUser(user);

  static String idForUser(AppUser? user) {
    if (user == null || user.isGuest) return '';
    if (user.accountId.isNotEmpty) return 'account:${user.accountId}';
    if (user.userId.isNotEmpty) return 'user:${user.userId}';
    if (user.loginName.isNotEmpty) {
      return 'name:${user.loginName.toLowerCase()}';
    }
    return '';
  }

  /// Whether [other] is the same account, regardless of a renewed token.
  bool matchesUser(AppUser? other) {
    final me = user;
    if (me == null || other == null) return false;
    if (me.accountId.isNotEmpty || other.accountId.isNotEmpty) {
      return me.accountId == other.accountId;
    }
    return me.loginName.isNotEmpty &&
        me.loginName.toLowerCase() == other.loginName.toLowerCase();
  }

  Map<String, dynamic> toJson() => {
    'token': session.token,
    'expiry': session.expiry,
    'user': user?.toJson(),
    'commentAuth': session.commentAuth,
    'notiAuth': session.notiAuth,
    'loginMethod': loginMethod,
    'lastUsed': lastUsed,
  };

  /// Reads one stored entry, returning null when it is incomplete, corrupt or
  /// belongs to a guest session (guests are never shown in the switcher).
  static SavedAccount? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = raw.cast<String, dynamic>();
    final userJson = json['user'];
    final user = userJson is Map
        ? AppUser.fromJson(userJson.cast<String, dynamic>())
        : null;
    final token = json['token']?.toString() ?? '';
    if (user == null || user.isGuest || token.isEmpty) return null;
    return SavedAccount(
      session: AuthSession(
        token: token,
        expiry: (json['expiry'] as num?)?.toInt() ?? 0,
        user: user,
        commentAuth: json['commentAuth']?.toString() ?? '',
        notiAuth: json['notiAuth']?.toString() ?? '',
      ),
      loginMethod: (json['loginMethod'] as num?)?.toInt() ?? 1,
      lastUsed: (json['lastUsed'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Persists the accounts available to the switcher.
///
/// The active login still lives in the regular session keys used by [Api]
/// (`token`, `user`, …), so the rest of the app keeps working unchanged. The
/// store only keeps the other accounts ready to be activated by
/// [Api.activateSession].
class AccountStore {
  AccountStore(this.prefs);

  static const _key = 'saved_accounts_v1';

  final SharedPreferences prefs;
  final List<SavedAccount> _accounts = [];

  /// Saved accounts, most recently used first.
  List<SavedAccount> get accounts {
    final sorted = [..._accounts]
      ..sort((a, b) {
        final byRecency = b.lastUsed.compareTo(a.lastUsed);
        if (byRecency != 0) return byRecency;
        return a.handle.toLowerCase().compareTo(b.handle.toLowerCase());
      });
    return List.unmodifiable(sorted);
  }

  Future<void> load() async {
    _accounts.clear();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        final account = SavedAccount.tryFromJson(item);
        if (account != null) _accounts.add(account);
      }
    } catch (e) {
      logError('Discarding corrupt saved accounts: $e');
    }
  }

  SavedAccount? byId(String id) {
    for (final account in _accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  /// Stores [session] and replaces the previous entry for the same account.
  Future<SavedAccount?> remember(
    AuthSession session, {
    required int loginMethod,
  }) async {
    final account = SavedAccount(
      session: session,
      loginMethod: loginMethod,
      lastUsed: DateTime.now().millisecondsSinceEpoch,
    );
    if (!account.isValid || account.id.isEmpty) return null;
    final index = _accounts.indexWhere((saved) => saved.id == account.id);
    if (index >= 0) {
      _accounts[index] = account;
    } else {
      _accounts.add(account);
    }
    await _persist();
    return account;
  }

  /// Saves the login currently used by [api], if it is a real account.
  ///
  /// Called before switching away (so a renewed token is not lost), after a
  /// profile refresh (so avatars and preferences stay current) and at startup.
  Future<SavedAccount?> saveCurrent(Api api) async {
    final session = api.activeSession;
    if (session == null || !api.isLoggedIn) return null;
    return remember(session, loginMethod: api.loginMethod);
  }

  /// Drops the login currently used by [api] from the switcher.
  Future<void> forgetCurrent(Api api) async {
    final id = SavedAccount.idForUser(api.user);
    if (id.isEmpty) return;
    _accounts.removeWhere((account) => account.id == id);
    await _persist();
  }

  Future<void> remove(SavedAccount account) async {
    _accounts.removeWhere((saved) => saved.id == account.id);
    await _persist();
  }

  Future<void> _persist() async {
    if (_accounts.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(
      _key,
      jsonEncode([for (final account in _accounts) account.toJson()]),
    );
  }
}
