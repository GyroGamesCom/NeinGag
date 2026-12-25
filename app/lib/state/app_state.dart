import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/accounts.dart';
import '../core/api/api.dart';
import '../core/db.dart';
import '../core/image_cache.dart';
import '../core/log.dart';
import '../core/post_fingerprinter.dart';
import '../core/settings.dart';
import '../core/social_auth.dart';
import '../models/api_models.dart';
import '../models/models.dart';
import 'block_lists.dart';

class AppState extends ChangeNotifier {
  late final SharedPreferences prefs;
  late final Api api;
  late final AccountStore accounts;
  late final SettingsStore settings;
  late final BlockLists _blockLists;
  final LocalDb db = LocalDb.instance;

  PostFingerprinter? _fingerprinter;
  PostFingerprinter get fingerprinter =>
      _fingerprinter ??= ImagePostFingerprinter();

  bool ready = false;
  String? startupError;

  /// Unread notifications reported by 9GAG's notification service. The bell
  /// icon shows it as a badge; it is cleared when the notification screen is
  /// opened, matching the original app.
  int notificationUnreadCount = 0;

  bool _refreshingNotificationBadge = false;
  bool _notificationRefreshQueued = false;
  int _notificationBadgeVersion = 0;
  Future<void>? _notificationSeenFuture;
  int _notificationSeenVersion = -1;

  /// Feed videos do not auto-start until the user has started one video in this
  /// app session. After that first play, scrolling to a video starts it.
  bool videoAutoplayUnlocked = false;

  AppUser? get user => api.user;
  bool get isLoggedIn => api.isLoggedIn;
  bool get feedCanAutoplay => settings.autoplayVideos && videoAutoplayUnlocked;

  /// Accounts remembered by the switcher, most recently used first.
  List<SavedAccount> get savedAccounts => accounts.accounts;

  /// Human-readable name of the provider used for the current session.
  String get loginMethodName => switch (api.loginMethod) {
    1 => '9GAG',
    2 => 'Facebook',
    4 => 'Google',
    7 => 'Apple',
    _ => 'guest',
  };

  bool get hasPassword => user?.hasPassword ?? true;
  bool get emailVerified => user?.emailVerified ?? false;

  void unlockVideoAutoplay() {
    if (videoAutoplayUnlocked) return;
    videoAutoplayUnlocked = true;
    notifyListeners();
  }

  /// Incremented whenever the user changes a content preference, so an
  /// in-flight profile refresh cannot overwrite the optimistic toggle state.
  int _contentPreferencesVersion = 0;

  /// Incremented whenever a post vote is stored locally, so open feeds keep
  /// their vote filter in sync for future refreshed pages.
  int _postVoteVersion = 0;
  int get postVoteVersion => _postVoteVersion;

  /// Incremented whenever a seen-thumbnail fingerprint is stored or cleared,
  /// so open feeds can drop reposts that are already in their lists.
  int _repostVersion = 0;
  int get repostVersion => _repostVersion;

  /// Post ids recorded as seen this session. Kept in memory synchronously so a
  /// refresh never races the database write and lets an already-visible post
  /// slip back into the feed.
  final Set<String> _seenThisSession = <String>{};

  /// Whether [postId] was recorded as seen in this session.
  bool isPostSeen(String postId) => _seenThisSession.contains(postId);

  /// Every post id in the seen cache, including posts recorded this session
  /// whose database write may still be in flight.
  Future<Set<String>> seenPostIds() async {
    final ids = await db.seenIds();
    ids.addAll(_seenThisSession);
    return ids;
  }

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    api = Api(prefs);
    accounts = AccountStore(prefs);
    await accounts.load();
    settings = SettingsStore();
    await settings.load();
    unawaited(_pruneRepostFingerprints());
    _blockLists = BlockLists(api: api);
    try {
      await api.ensureSession();
    } catch (e) {
      startupError = e.toString();
      logError('startup error: $e');
    }
    if (isLoggedIn) {
      // Accounts created by older builds are not in the switcher yet, and the
      // active token may have been renewed since it was last saved.
      await accounts.saveCurrent(api);
      // Keep the cached toggles active while the cloud profile is refreshed.
      unawaited(refreshCloudContentSettings());
      unawaited(refreshNotificationUnreadCount());
    }
    ready = true;
    notifyListeners();
  }

  /// Pulls the unread notification count used by the bell badge.
  Future<void> refreshNotificationUnreadCount() async {
    if (!isLoggedIn) {
      _setNotificationUnreadCount(0);
      return;
    }
    if (_refreshingNotificationBadge) {
      // A refresh requested while another one is in flight (for example on
      // resume) runs once the current one finishes so it cannot be lost.
      _notificationRefreshQueued = true;
      return;
    }
    _refreshingNotificationBadge = true;
    try {
      do {
        _notificationRefreshQueued = false;
        await _refreshNotificationUnreadCountOnce();
      } while (_notificationRefreshQueued && isLoggedIn);
    } finally {
      _refreshingNotificationBadge = false;
    }
  }

  Future<void> _refreshNotificationUnreadCountOnce() async {
    // Do not read the count while a mark-as-seen request is still in flight;
    // the server may still report the old unread count until it completes.
    final pendingSeen = _notificationSeenFuture;
    if (pendingSeen != null &&
        _notificationSeenVersion == _notificationBadgeVersion) {
      await pendingSeen;
    }
    if (!isLoggedIn) {
      _setNotificationUnreadCount(0);
      return;
    }
    final version = _notificationBadgeVersion;
    int count;
    try {
      count = await api.notificationUnreadCount();
    } catch (e) {
      // The badge is cosmetic; a failed lookup must not break startup.
      logError('notification badge error: $e');
      return;
    }
    if (!isLoggedIn || version != _notificationBadgeVersion) return;
    if (count <= 0) {
      _setNotificationUnreadCount(0);
      return;
    }

    // The read-state service can keep counting a notification that was
    // deleted from the inbox. Check that the inbox still has an unread entry
    // before showing its badge; an empty/all-read inbox means the count is
    // stale and should be cleared instead of showing a ghost notification.
    bool hasUnread;
    try {
      final page = await api.notifications();
      hasUnread = page.hasUnread;
    } catch (e) {
      logError('notification badge verification error: $e');
      if (!isLoggedIn || version != _notificationBadgeVersion) return;
      _setNotificationUnreadCount(count);
      return;
    }
    if (!isLoggedIn || version != _notificationBadgeVersion) return;
    if (hasUnread) {
      _setNotificationUnreadCount(count);
      return;
    }
    unawaited(markNotificationsSeen());
  }

  /// Clears the bell badge and tells the notification service the user has
  /// seen the notifications. Called when the notification screen opens.
  Future<void> markNotificationsSeen() async {
    final version = ++_notificationBadgeVersion;
    _setNotificationUnreadCount(0);
    if (!isLoggedIn) return;
    final future = _ackNotificationsSeen();
    _notificationSeenFuture = future;
    _notificationSeenVersion = version;
    try {
      await future;
    } finally {
      if (identical(_notificationSeenFuture, future)) {
        _notificationSeenFuture = null;
      }
    }
  }

  Future<void> _ackNotificationsSeen() async {
    try {
      await api.markNotificationsSeen();
    } catch (e) {
      logError('Failed to update notification read state: $e');
    }
  }

  /// Marks one notification as read on the account.
  Future<void> markNotificationRead(String id) async {
    if (!isLoggedIn || id.isEmpty) return;
    try {
      await api.markNotificationItemsRead([id]);
    } catch (e) {
      logError('Failed to mark notification as read: $e');
    }
  }

  /// Marks every notification as read, backing the "Read all" action.
  Future<void> markAllNotificationsRead() async {
    _notificationBadgeVersion++;
    _setNotificationUnreadCount(0);
    if (!isLoggedIn) return;
    try {
      await api.markAllNotificationItemsRead();
    } catch (e) {
      logError('Failed to mark all notifications as read: $e');
    }
  }

  void _setNotificationUnreadCount(int value) {
    final next = value < 0 ? 0 : value;
    if (next == notificationUnreadCount) return;
    notificationUnreadCount = next;
    notifyListeners();
  }

  /// Copies the signed-in account's content preferences into the local
  /// settings. Called after login and whenever `/v2/user-profile` refreshes.
  Future<void> _adoptAccountContentSettings() async {
    final account = api.user;
    if (account == null || account.isGuest) return;
    await settings.applyAccountContentPreferences(
      safeMode: account.safeMode,
      offensiveMode: account.offensiveMode,
    );
  }

  /// Pulls the latest Safe browsing / Hide offensive comments values from the
  /// 9GAG profile. Failures leave the locally cached values in place.
  Future<void> refreshCloudContentSettings() async {
    if (!isLoggedIn) return;
    final accountId = user?.accountId ?? '';
    final userId = user?.userId ?? '';
    final version = _contentPreferencesVersion;
    try {
      await api.refreshSelfProfile();
      final current = api.user;
      if (!isLoggedIn || current == null) return;
      if (accountId.isNotEmpty && current.accountId != accountId) return;
      if (userId.isNotEmpty && current.userId != userId) return;
      if (version != _contentPreferencesVersion) return;
      await settings.applyAccountContentPreferences(
        safeMode: current.safeMode,
        offensiveMode: current.offensiveMode,
      );
      await accounts.saveCurrent(api);
      notifyListeners();
    } catch (e) {
      logError('cloud settings error: $e');
    }
  }

  Future<void> login(String loginName, String password) async {
    await _preserveActiveAccount();
    await api.login(loginName, password);
    await accounts.saveCurrent(api);
    await _adoptAccountContentSettings();
    notifyListeners();
    unawaited(refreshNotificationUnreadCount());
  }

  Future<void> signUpWithEmail({
    required String email,
    required String fullName,
    required String password,
    bool ageVerified = true,
  }) async {
    await _preserveActiveAccount();
    await api.signUpWithEmail(
      email: email,
      fullName: fullName,
      password: password,
      ageVerified: ageVerified,
    );
    await accounts.saveCurrent(api);
    await _adoptAccountContentSettings();
    notifyListeners();
    unawaited(refreshNotificationUnreadCount());
  }

  Future<void> loginWithSocial(
    SocialProvider provider,
    String accessToken,
  ) async {
    await _preserveActiveAccount();
    await api.loginSocial(provider, accessToken);
    await accounts.saveCurrent(api);
    await _adoptAccountContentSettings();
    notifyListeners();
    unawaited(refreshNotificationUnreadCount());
  }

  Future<void> forgotPassword(String email) async {
    await api.forgotPassword(email);
  }

  Future<void> changePassword(
    String oldPassword,
    String newPassword,
    String newPasswordRepeat,
  ) async {
    await api.changePassword(oldPassword, newPassword, newPasswordRepeat);
  }

  Future<void> setPassword(String newPassword) async {
    await api.setPassword(newPassword);
    await api.refreshSelfProfile();
    notifyListeners();
  }

  Future<void> resendVerification() async {
    await api.resendVerification();
  }

  Future<void> deleteAccount(String password) async {
    await api.deleteAccount(password);
    await accounts.forgetCurrent(api);
    await _leaveActiveAccount();
  }

  Future<void> refreshProfile() async {
    await api.refreshSelfProfile();
    await _adoptAccountContentSettings();
    await accounts.saveCurrent(api);
    notifyListeners();
  }

  Future<void> logout() async {
    await accounts.forgetCurrent(api);
    await _leaveActiveAccount();
  }

  /// Switches the active login to a saved account.
  ///
  /// Feed lists and their scroll controllers are deliberately left untouched,
  /// so every tab stays exactly where the user left it while the same [Api]
  /// instance starts sending the new account's token. An expired token renews
  /// itself on the next request just like the active session always does.
  Future<void> switchAccount(SavedAccount account) async {
    if (_isActiveAccount(account)) return;
    // A renewal that started for the old account must not overwrite the
    // session this switch is about to install.
    await api.renewalIdle;
    await _preserveActiveAccount();
    final target = accounts.byId(account.id) ?? account;
    await api.activateSession(target.session, loginMethod: target.loginMethod);
    await accounts.saveCurrent(api);
    await _adoptAccountContentSettings();
    await settings.clearPushNotificationServerData();
    _notificationBadgeVersion++;
    _setNotificationUnreadCount(0);
    notifyListeners();
    unawaited(refreshCloudContentSettings());
    unawaited(refreshNotificationUnreadCount());
  }

  /// Leaves the signed-in account but keeps it in the switcher.
  Future<void> switchToGuest() async {
    if (!isLoggedIn) return;
    await _preserveActiveAccount();
    await _leaveActiveAccount();
  }

  /// Removes an account from the switcher. Removing the active account signs
  /// out to guest, keeping the other saved accounts available.
  Future<void> removeSavedAccount(SavedAccount account) async {
    if (_isActiveAccount(account)) {
      await logout();
      return;
    }
    await accounts.remove(account);
    notifyListeners();
  }

  Future<void> refreshGuest() async {
    await api.guestToken();
    notifyListeners();
  }

  /// Signs out of the active account and starts a guest session.
  Future<void> _leaveActiveAccount() async {
    await api.logout();
    await settings.clearPushNotificationServerData();
    try {
      await api.guestToken();
    } catch (e) {
      // The account is signed out locally even when the guest token request
      // fails; the next refreshGuest retries it.
      logError('Failed to refresh guest token: $e');
    }
    await settings.applyAccountContentPreferences(
      safeMode: false,
      offensiveMode: true,
    );
    _notificationBadgeVersion++;
    _setNotificationUnreadCount(0);
    notifyListeners();
  }

  /// Saves the active login before another one replaces it, so a token renewed
  /// since the account was stored is not lost.
  Future<void> _preserveActiveAccount() async {
    if (!isLoggedIn) return;
    await accounts.saveCurrent(api);
  }

  bool _isActiveAccount(SavedAccount account) {
    if (!isLoggedIn) return false;
    return account.matchesUser(api.user);
  }

  Future<void> setThemeMode(ThemeMode value) async {
    await settings.setThemeMode(value);
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    await settings.setDarkMode(value);
    notifyListeners();
  }

  Future<void> setDimScreenMode(DimScreenMode value) async {
    await settings.setDimScreenMode(value);
    notifyListeners();
  }

  Future<void> setShowSeen(bool value) async {
    await settings.setShowSeen(value);
    notifyListeners();
  }

  Future<void> setHideReposts(bool value) async {
    await settings.setHideReposts(value);
    notifyListeners();
  }

  Future<void> setHidePolls(bool value) async {
    await settings.setHidePolls(value);
    notifyListeners();
  }

  Future<void> setImagesOnlyFeed(bool value) async {
    await settings.setImagesOnlyFeed(value);
    notifyListeners();
  }

  Future<void> setRepostRetention(RepostRetention value) async {
    if (settings.repostRetention == value) return;
    await settings.setRepostRetention(value);
    await _pruneRepostFingerprints();
    notifyListeners();
  }

  Future<void> _pruneRepostFingerprints() async {
    final cutoff =
        DateTime.now().millisecondsSinceEpoch -
        settings.repostRetention.days * Duration.millisecondsPerDay;
    try {
      await db.pruneSeenFingerprints(before: cutoff);
    } catch (e) {
      logError('Failed to prune repost fingerprints: $e');
    }
  }

  Future<void> setAutoplayVideos(bool value) async {
    await settings.setAutoplayVideos(value);
    notifyListeners();
  }

  Future<void> setVideoSound(bool value) async {
    await settings.setVideoSound(value);
    notifyListeners();
  }

  Future<void> setKeepVideoPlaying(bool value) async {
    await settings.setKeepVideoPlaying(value);
    notifyListeners();
  }

  Future<void> setDoubleTapFullscreen(bool value) async {
    await settings.setDoubleTapFullscreen(value);
    notifyListeners();
  }

  Future<void> setFullscreenOverlay(bool value) async {
    await settings.setFullscreenOverlay(value);
    notifyListeners();
  }

  Future<void> setSwipeNextPost(bool value) async {
    await settings.setSwipeNextPost(value);
    notifyListeners();
  }

  Future<void> setGestureHaptics(bool value) async {
    await settings.setGestureHaptics(value);
    notifyListeners();
  }

  Future<void> setFollowThreadOnReply(bool value) async {
    await settings.setFollowThreadOnReply(value);
    notifyListeners();
  }

  Future<void> setNestSubReplies(bool value) async {
    await settings.setNestSubReplies(value);
    notifyListeners();
  }

  Future<void> setPullToRefresh(bool value) async {
    await settings.setPullToRefresh(value);
    notifyListeners();
  }

  Future<void> setAutoHideTabBar(bool value) async {
    await settings.setAutoHideTabBar(value);
    notifyListeners();
  }

  Future<void> setNotificationsOffAll(bool value) async {
    await settings.setNotificationsOffAll(value);
    notifyListeners();
  }

  Future<void> setNotificationOption(String id, bool value) async {
    await settings.setNotificationOption(id, value);
    notifyListeners();
  }

  /// Fetches the account's per-type push categories and caches them locally.
  Future<UserPushSettings> loadPushNotificationSettings() async {
    final data = await api.userPushSettings();
    await settings.setPushNotificationData(
      types: data.types,
      settings: data.settings,
    );
    notifyListeners();
    return data;
  }

  Future<void> updatePushNotificationSettings(Map<String, int> values) async {
    await api.updateUserPushSettings(values);
    await settings.setPushNotificationSettings(values);
    notifyListeners();
  }

  /// Updates Safe browsing mode locally and, when signed in, on the 9GAG
  /// profile. A failed cloud update restores the previous local value so the
  /// toggle never drifts from the account setting.
  Future<void> setSafeBrowsing(bool value) async {
    final previous = settings.safeBrowsing;
    if (previous == value) return;
    _contentPreferencesVersion++;
    await settings.setSafeBrowsing(value);
    notifyListeners();
    if (!isLoggedIn) return;
    final account = api.user;
    try {
      await api.updateContentSettings(safeMode: value);
    } catch (e) {
      await settings.setSafeBrowsing(previous);
      notifyListeners();
      rethrow;
    }
    if (account != null &&
        isLoggedIn &&
        api.user?.accountId == account.accountId) {
      try {
        await api.updateCachedUser(account.copyWith(safeMode: value));
      } catch (e) {
        // The cloud value is authoritative; a failed local cache write will
        // be fixed by the next profile refresh.
        logError('Failed to update safe mode: $e');
      }
    }
  }

  /// Updates Hide offensive comments locally and, when signed in, through the
  /// account `settings` endpoint (`offensiveMode`).
  Future<void> setHideOffensiveComments(bool value) async {
    final previous = settings.hideOffensiveComments;
    if (previous == value) return;
    _contentPreferencesVersion++;
    await settings.setHideOffensiveComments(value);
    notifyListeners();
    if (!isLoggedIn) return;
    final account = api.user;
    try {
      await api.updateContentSettings(hideOffensiveComments: value);
    } catch (e) {
      await settings.setHideOffensiveComments(previous);
      notifyListeners();
      rethrow;
    }
    if (account != null &&
        isLoggedIn &&
        api.user?.accountId == account.accountId) {
      try {
        await api.updateCachedUser(account.copyWith(offensiveMode: value));
      } catch (e) {
        // The cloud value is authoritative; a failed local cache write will
        // be fixed by the next profile refresh.
        logError('Failed to update offensive mode: $e');
      }
    }
  }

  Future<void> togglePinnedInterest(String tag) async {
    await settings.togglePinnedInterest(tag);
    notifyListeners();
  }

  /// Adds a custom interest and rebuilds listeners when it was accepted.
  Future<bool> addCustomInterest(String interest) async {
    final added = await settings.addCustomInterest(interest);
    if (added) notifyListeners();
    return added;
  }

  Future<void> removeCustomInterest(String interest) async {
    await settings.removeCustomInterest(interest);
    notifyListeners();
  }

  Future<List<String>> loadBlockedTitles({bool refresh = false}) async {
    if (refresh && isLoggedIn) {
      final list = await api.blockedTitles();
      await settings.setBlockedTitles(list);
      notifyListeners();
    }
    return settings.blockedTitles.toList()..sort();
  }

  Future<List<String>> addBlockedTitles(Iterable<String> titles) async {
    final list = await _blockLists.addEntries(
      local: settings.blockedTitles.toList(),
      values: titles,
      entryOf: (value) => value.trim(),
      keyOf: (value) => value.trim().toLowerCase(),
      fetchServer: api.blockedTitles,
      pushServer: api.addBlockedTitles,
    );
    await settings.setBlockedTitles(list);
    notifyListeners();
    return settings.blockedTitles.toList()..sort();
  }

  Future<List<String>> removeBlockedTitle(String title) async {
    if (isLoggedIn) {
      final list = await api.removeBlockedTitle(title);
      await settings.setBlockedTitles(list);
    } else {
      await settings.unblockTitle(title);
    }
    notifyListeners();
    return settings.blockedTitles.toList()..sort();
  }

  Future<List<String>> loadBlockedTags({bool refresh = false}) async {
    if (refresh && isLoggedIn) {
      final list = await api.blockedTags();
      await settings.setBlockedTags(list);
      notifyListeners();
    }
    return settings.blockedTags.toList()..sort();
  }

  Future<List<String>> addBlockedTags(Iterable<String> tags) async {
    final list = await _blockLists.addEntries(
      local: settings.blockedTags.toList(),
      values: tags,
      entryOf: SettingsStore.normalizeTag,
      keyOf: SettingsStore.normalizeTag,
      fetchServer: api.blockedTags,
      pushServer: api.addBlockedTags,
    );
    await settings.setBlockedTags(list);
    notifyListeners();
    return settings.blockedTags.toList()..sort();
  }

  Future<List<String>> removeBlockedTag(String tag) async {
    if (isLoggedIn) {
      final list = await api.removeBlockedTag(tag);
      await settings.setBlockedTags(list);
    } else {
      await settings.unblockTag(tag);
    }
    notifyListeners();
    return settings.blockedTags.toList()..sort();
  }

  Future<void> blockTag(String tag) async {
    final wasBlocked = settings.isTagBlocked(tag);
    await settings.blockTag(tag);
    notifyListeners();
    if (wasBlocked || !isLoggedIn) return;
    try {
      final server = await api.blockedTags();
      final merged = <String>{...server, ...settings.blockedTags};
      final list = await api.addBlockedTags(merged.toList());
      await settings.setBlockedTags(list);
      notifyListeners();
    } catch (e) {
      // Keep the local block even when the server sync fails.
      logError('Failed to add blocked tags: $e');
    }
  }

  Future<void> unblockTag(String tag) async {
    final wasBlocked = settings.isTagBlocked(tag);
    await settings.unblockTag(tag);
    notifyListeners();
    if (!wasBlocked || !isLoggedIn) return;
    try {
      final list = await api.removeBlockedTag(tag);
      await settings.setBlockedTags(list);
      notifyListeners();
    } catch (e) {
      // Keep the local unblock even when the server sync fails.
      logError('Failed to remove blocked tag: $e');
    }
  }

  Future<void> blockTitle(String title) async {
    await settings.blockTitle(title);
    notifyListeners();
  }

  Future<void> blockInterest(String interest) async {
    await settings.blockInterest(interest);
    notifyListeners();
  }

  Future<void> unblockInterest(String interest) async {
    await settings.unblockInterest(interest);
    notifyListeners();
  }

  Future<List<AppUser>> loadBlockedUsers() async {
    if (!isLoggedIn) return const [];
    final users = await api.blockedUsers();
    await db.replaceBlockedUsers(
      users.map((user) => user.accountId).where((id) => id.isNotEmpty),
    );
    notifyListeners();
    return users;
  }

  Future<void> unblockUser(String accountId) async {
    await api.unblockUser(accountId);
    await db.unblockUser(accountId);
    notifyListeners();
  }

  Future<void> setPostActionVisible(String id, bool value) async {
    await settings.setActionVisible(id, value);
    notifyListeners();
  }

  Future<void> setPostActionX(String id, double x) async {
    await settings.setActionX(id, x);
    notifyListeners();
  }

  Future<void> resetPostActions() async {
    await settings.resetPostActions();
    notifyListeners();
  }

  Future<void> clearSeen() async {
    _seenThisSession.clear();
    await db.clearSeen();
    _repostVersion++;
    notifyListeners();
  }

  /// Records [post] as seen and remembers its thumbnail fingerprint so later
  /// reposts of the same image can be hidden from the feeds.
  Future<void> recordSeen(Post post) async {
    if (post.id.isEmpty) return;
    _seenThisSession.add(post.id);
    await db.addSeen(post);
    final hash = await fingerprinter.fingerprint(post);
    if (hash == null) return;
    await db.addSeenFingerprint(post.id, hash);
    _repostVersion++;
    notifyListeners();
  }

  /// Records the active vote on [postId] locally so the main feeds skip posts
  /// the user already upvoted or downvoted when they refresh. A zero vote
  /// clears it.
  Future<void> recordPostVote(String postId, int score) async {
    if (postId.isEmpty) return;
    await db.setPostVote(postId, score);
    _postVoteVersion++;
    notifyListeners();
  }

  Future<void> clearImageCache() async {
    await AppImageCache.manager.emptyCache();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    notifyListeners();
  }

  Future<void> savePost(Post post, bool save) async {
    if (save) {
      await db.saveLocal(post);
    } else {
      await db.removeLocal(post.id);
    }
    if (isLoggedIn) {
      try {
        await api.savePost(post.id, save, feedId: post.feedId);
      } catch (e) {
        // Local save is still kept if the server call fails.
        logError('Failed to save post: $e');
      }
    }
    notifyListeners();
  }

  /// Permanently deletes [post] from the account and drops its local copies.
  ///
  /// The caller removes the card from whatever list is on screen; this method
  /// only performs the server request and clears the post's saved data.
  Future<void> deletePost(Post post) async {
    if (!isLoggedIn) throw StateError('Log in to delete posts');
    await api.deletePost(post.id);
    await db.removeLocal(post.id);
    notifyListeners();
  }

  Future<void> blockUser(Post post) async {
    await blockUserAccount(post.creator?.accountId ?? '');
  }

  /// Blocks an account from posts and comments alike. The local block is kept
  /// even for guests or when the server sync fails.
  Future<void> blockUserAccount(String accountId) async {
    if (accountId.isEmpty) return;
    if (isLoggedIn) {
      try {
        await api.blockUser(accountId);
      } catch (e) {
        logError('Failed to block user: $e');
      }
    }
    await db.blockUser(accountId);
    notifyListeners();
  }
}
