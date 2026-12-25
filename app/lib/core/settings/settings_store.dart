import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../log.dart';
import 'action_specs.dart' as specs;

/// How the dim-screen layer is applied.
///
/// [automatic] dims whenever the app is showing its dark theme, including the
/// automatic (system) theme mode.
enum DimScreenMode { off, on, automatic }

/// How long seen-thumbnail fingerprints stay available for hiding reposts.
enum RepostRetention {
  days30(30, '30 days'),
  days90(90, '90 days'),
  months6(180, '6 months'),
  year1(365, '1 year');

  const RepostRetention(this.days, this.label);

  final int days;
  final String label;

  Duration get duration => Duration(days: days);
}

class SettingsStore extends ChangeNotifier {
  static const _kThemeMode = 'setting_theme_mode';
  static const _kDark = 'setting_dark'; // legacy key, migrated on first load
  static const _kDimScreenMode = 'setting_dim_screen_mode';
  static const _kShowSeen = 'setting_show_seen';
  static const _kHideReposts = 'setting_hide_reposts';
  static const _kHidePolls = 'setting_hide_polls';
  static const _kImagesOnlyFeed = 'setting_images_only_feed';
  static const _kRepostRetention = 'setting_repost_retention_days';
  static const _kAutoplay = 'setting_autoplay_videos';
  static const _kVideoSound = 'setting_video_sound';
  static const _kKeepVideoPlaying = 'setting_keep_video_playing';
  static const _kDoubleTapFullscreen = 'setting_double_tap_fullscreen';
  static const _kFullscreenOverlay = 'setting_fullscreen_overlay';
  static const _kSwipeNextPost = 'setting_swipe_next_post';
  static const _kGestureHaptics = 'setting_gesture_haptics';
  static const _kFollowThreadOnReply = 'setting_follow_thread_on_reply';
  static const _kNestSubReplies = 'setting_nest_sub_replies';
  static const _kPullToRefresh = 'setting_pull_to_refresh';
  static const _kAutoHideTabBar = 'setting_auto_hide_tab_bar';
  static const _kSafeBrowsing = 'setting_safe_browsing';
  static const _kHideOffensiveComments = 'setting_hide_offensive_comments';
  static const _kPinnedInterests = 'setting_pinned_interests';
  static const _kCustomInterests = 'setting_custom_interests';
  static const _kBlockedTitles = 'setting_blocked_titles';
  static const _kBlockedInterests = 'setting_blocked_interests';
  static const _kBlockedTags = 'setting_blocked_tags';
  static const _kNotificationsOffAll = 'setting_notifications_off_all';
  static const _kNotificationOptionPrefix = 'setting_notification_option_';
  static const _kPushNotificationTypes = 'setting_push_notification_types';
  static const _kPushNotificationSettings =
      'setting_push_notification_settings';
  static const _kPushNotificationBackup = 'setting_push_notification_backup';
  static const _kActionVisiblePrefix = 'setting_action_visible_';
  static const _kActionSlotPrefix = 'setting_action_slot_';
  static const _kActionXPrefix = 'setting_action_pos_x_';
  static const _kActionYPrefix = 'setting_action_pos_y_';

  /// Normalised horizontal position (0..1) of each button. Vertical position
  /// is always centred so the row stays on one line.
  static const _defaultActionX = {
    'up': 0.0,
    'down': 0.28,
    'comments': 0.56,
    'save': 0.84,
    'browser': 1.0,
  };

  static const _legacyDefaultSlots = {
    'up': 'left',
    'down': 'left',
    'comments': 'left',
    'save': 'right',
    'browser': 'right',
  };

  ThemeMode themeMode = ThemeMode.system;

  /// Dim-screen setting. Automatic (the default) follows the dark theme, so
  /// the screen is dimmed in a manually enabled dark theme as well as one that
  /// comes from the system appearance.
  DimScreenMode dimScreenMode = DimScreenMode.automatic;
  bool showSeen = false;

  /// Hides posts whose thumbnail matches a post already scrolled past, even
  /// when another user reposted it.
  bool hideReposts = true;

  /// Skips poll posts in feeds. On by default.
  bool hidePolls = true;

  /// Feed display mode: when on, feeds show only still images and GIFs.
  /// Videos, text and poll posts are hidden and GIF playback is muted.
  bool imagesOnlyFeed = false;

  /// How long seen-thumbnail fingerprints are kept for repost detection.
  RepostRetention repostRetention = RepostRetention.days90;

  bool autoplayVideos = true;

  /// Play audio from videos. Off by default so feed videos start silently
  /// until the user turns sound on from the top bar or settings.
  bool videoSound = false;

  /// Whether video playback should currently be audible. Images & GIFs only
  /// mode always stays silent, even if video sound was left enabled.
  bool get playVideoSound => videoSound && !imagesOnlyFeed;
  bool keepVideoPlaying = true;
  bool doubleTapFullscreen = true;
  bool fullscreenOverlay = false;

  /// Swiping left on fullscreen media opens the next post in the viewer.
  /// Off by default: a horizontal drag is also how zoomed photos are panned,
  /// so the gesture is opt-in.
  bool swipeNextPost = false;

  /// Tactile feedback while swiping and dragging in the post viewer.
  bool gestureHaptics = false;

  /// Follow the comment thread when posting a comment or reply, matching the
  /// 9GAG "Follow thread on reply" setting (on by default there).
  bool followThreadOnReply = true;

  /// Group a sub-reply under the comment its leading `@name` answers instead
  /// of showing 9GAG's flat second level. This only changes how the thread is
  /// drawn; replies are still posted with the original two-level rules.
  bool nestSubReplies = true;
  bool pullToRefresh = true;
  bool autoHideTabBar = true;

  /// Account content preferences. Both mirror the toggles in the original
  /// 9GAG app's profile settings and are synced through `POST /v2/settings`
  /// when signed in.
  ///
  /// Safe browsing covers NSFW media in feeds; hide-offensive masks comments
  /// 9GAG flags as offensive. The guest defaults match the original app:
  /// safe browsing off, offensive-comment filter on.
  bool safeBrowsing = false;
  bool hideOffensiveComments = true;

  final Set<String> pinnedInterests = {};

  /// Interests added by the user, shown after the built-in list in the
  /// Interests menu. Kept in insertion order as entered (spaces and a leading
  /// `#` are removed); duplicate matching is case-insensitive.
  final List<String> customInterests = [];

  /// Words and phrases hidden from post titles. Kept as entered; matching is
  /// case-insensitive.
  final Set<String> blockedTitles = {};

  /// Interests hidden from feeds. Stored lowercase so matches are
  /// case-insensitive, like the original app.
  final Set<String> blockedInterests = {};

  /// Tags hidden from feeds and search results. Stored lowercase so matches are
  /// case-insensitive, like the original app.
  final Set<String> blockedTags = {};

  /// Master switch for the push-notification settings page. While it is on,
  /// every individual notification is treated as off; turning it back off
  /// restores the choices kept in [notificationOptions].
  bool notificationsOffAll = false;

  /// Per-type reminder choices. They stay intact while [notificationsOffAll]
  /// is on so the master switch can be reverted without losing them.
  final Map<String, bool> notificationOptions = {
    for (final spec in specs.notificationSettingSpecs)
      spec.id: spec.defaultValue,
  };

  /// Categories and on/off values returned by the 9GAG
  /// `user-push-settings` endpoint. Cached so the page still shows something
  /// when the network is unavailable.
  Map<String, String> pushNotificationTypes = {};
  Map<String, int> pushNotificationSettings = {};

  /// The server values captured before "Turn off all" was enabled. Restored
  /// when the master switch is turned back off.
  Map<String, int> pushNotificationBackup = {};

  final Map<String, bool> actionVisible = {
    for (final spec in specs.postActionSpecs) spec.id: true,
  };
  final Map<String, double> actionX = {
    for (final spec in specs.postActionSpecs)
      spec.id: _defaultActionX[spec.id]!,
  };
  int actionConfigVersion = 0;

  bool get darkMode => themeMode == ThemeMode.dark;

  /// Whether the dim overlay should currently be applied.
  bool dimScreenActive(bool darkThemeActive) => switch (dimScreenMode) {
    DimScreenMode.off => false,
    DimScreenMode.on => true,
    DimScreenMode.automatic => darkThemeActive,
  };

  static String normalizeTag(String tag) => specs.normalizeTag(tag);

  static String normalizeInterest(String interest) =>
      specs.normalizeInterest(interest);

  /// Shapes user input into a single tag-like interest: trims, drops leading
  /// `#` markers and removes whitespace, so " #GTA 6 " becomes "GTA6".
  static String cleanCustomInterest(String interest) => interest
      .trim()
      .replaceFirst(RegExp(r'^#+'), '')
      .replaceAll(RegExp(r'\s+'), '');

  bool isTagBlocked(String tag) => blockedTags.contains(normalizeTag(tag));

  bool hasBlockedTag(Iterable<String> tags) => tags.any(isTagBlocked);

  bool hasBlockedTitle(String title) {
    if (blockedTitles.isEmpty) return false;
    final lower = title.toLowerCase();
    return blockedTitles.any(
      (word) => lower.contains(word.trim().toLowerCase()),
    );
  }

  bool isInterestBlocked(String interest) =>
      blockedInterests.contains(normalizeInterest(interest));

  bool hasBlockedInterest(Iterable<String> interests) =>
      interests.any(isInterestBlocked);

  /// True when the post should be hidden by any of the blocked content lists.
  bool isPostBlocked({
    required String title,
    required Iterable<String> tags,
    required Iterable<String> interests,
  }) =>
      hasBlockedTitle(title) ||
      hasBlockedTag(tags) ||
      hasBlockedInterest(interests);

  /// Whether an individual reminder is currently effective. The master switch
  /// masks every individual choice while it is on.
  bool isNotificationOptionEnabled(String id) =>
      !notificationsOffAll && (notificationOptions[id] ?? true);

  /// Number of individual reminders currently on (zero when everything is off).
  int get enabledNotificationOptionCount => notificationsOffAll
      ? 0
      : notificationOptions.values.where((enabled) => enabled).length;

  bool isActionVisible(String id) => actionVisible[id] ?? true;

  double actionXFor(String id) =>
      (actionX[id] ?? _defaultActionX[id] ?? 0).clamp(0.0, 1.0);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final storedMode = prefs.getString(_kThemeMode);
    if (storedMode == 'light' ||
        storedMode == 'dark' ||
        storedMode == 'system') {
      themeMode = ThemeMode.values.firstWhere((m) => m.name == storedMode);
    } else {
      // Older builds only stored a boolean dark-mode flag.
      themeMode = (prefs.getBool(_kDark) ?? false)
          ? ThemeMode.dark
          : ThemeMode.system;
    }
    final storedDimMode = prefs.getString(_kDimScreenMode);
    if (storedDimMode != null) {
      dimScreenMode = DimScreenMode.values.firstWhere(
        (mode) => mode.name == storedDimMode,
        orElse: () => DimScreenMode.automatic,
      );
    }
    showSeen = prefs.getBool(_kShowSeen) ?? false;
    hideReposts = prefs.getBool(_kHideReposts) ?? true;
    hidePolls = prefs.getBool(_kHidePolls) ?? true;
    imagesOnlyFeed = prefs.getBool(_kImagesOnlyFeed) ?? false;
    final storedRetentionDays = prefs.getInt(_kRepostRetention);
    repostRetention = RepostRetention.values.firstWhere(
      (option) => option.days == storedRetentionDays,
      orElse: () => RepostRetention.days90,
    );
    autoplayVideos = prefs.getBool(_kAutoplay) ?? true;
    videoSound = prefs.getBool(_kVideoSound) ?? false;
    keepVideoPlaying = prefs.getBool(_kKeepVideoPlaying) ?? true;
    doubleTapFullscreen = prefs.getBool(_kDoubleTapFullscreen) ?? true;
    fullscreenOverlay = prefs.getBool(_kFullscreenOverlay) ?? false;
    swipeNextPost = prefs.getBool(_kSwipeNextPost) ?? false;
    gestureHaptics = prefs.getBool(_kGestureHaptics) ?? false;
    followThreadOnReply = prefs.getBool(_kFollowThreadOnReply) ?? true;
    nestSubReplies = prefs.getBool(_kNestSubReplies) ?? true;
    pullToRefresh = prefs.getBool(_kPullToRefresh) ?? true;
    autoHideTabBar = prefs.getBool(_kAutoHideTabBar) ?? true;
    safeBrowsing = prefs.getBool(_kSafeBrowsing) ?? false;
    hideOffensiveComments = prefs.getBool(_kHideOffensiveComments) ?? true;
    pinnedInterests
      ..clear()
      ..addAll(prefs.getStringList(_kPinnedInterests) ?? const []);
    customInterests
      ..clear()
      ..addAll(
        (prefs.getStringList(_kCustomInterests) ?? const [])
            .map(cleanCustomInterest)
            .where((interest) => interest.isNotEmpty),
      );
    blockedTitles
      ..clear()
      ..addAll(
        (prefs.getStringList(_kBlockedTitles) ?? const [])
            .map((word) => word.trim())
            .where((word) => word.isNotEmpty),
      );
    blockedInterests
      ..clear()
      ..addAll(
        (prefs.getStringList(_kBlockedInterests) ?? const [])
            .map(normalizeInterest)
            .where((interest) => interest.isNotEmpty),
      );
    blockedTags
      ..clear()
      ..addAll(
        (prefs.getStringList(_kBlockedTags) ?? const []).map(normalizeTag),
      );
    notificationsOffAll = prefs.getBool(_kNotificationsOffAll) ?? false;
    for (final spec in specs.notificationSettingSpecs) {
      notificationOptions[spec.id] =
          prefs.getBool('$_kNotificationOptionPrefix${spec.id}') ??
          spec.defaultValue;
    }
    pushNotificationTypes = _decodeStringMap(
      prefs.getString(_kPushNotificationTypes),
    );
    pushNotificationSettings = _decodeIntMap(
      prefs.getString(_kPushNotificationSettings),
    );
    pushNotificationBackup = _decodeIntMap(
      prefs.getString(_kPushNotificationBackup),
    );
    final legacySlots = {
      for (final spec in specs.postActionSpecs)
        spec.id:
            prefs.getString('$_kActionSlotPrefix${spec.id}') ??
            _legacyDefaultSlots[spec.id]!,
    };
    final migrated = _xFromLegacySlots(legacySlots);
    for (final spec in specs.postActionSpecs) {
      actionVisible[spec.id] =
          prefs.getBool('$_kActionVisiblePrefix${spec.id}') ?? true;
      final x = prefs.getDouble('$_kActionXPrefix${spec.id}');
      actionX[spec.id] = x != null
          ? x.clamp(0.0, 1.0)
          : migrated[spec.id] ?? _defaultActionX[spec.id]!;
    }
    notifyListeners();
  }

  /// Converts the old left/center/right choice into horizontal positions.
  static Map<String, double> _xFromLegacySlots(Map<String, String> slots) {
    final result = <String, double>{};
    void place(String slot, double Function(int index, int count) xOf) {
      final ids = [
        for (final spec in specs.postActionSpecs)
          if (slots[spec.id] == slot) spec.id,
      ];
      for (var i = 0; i < ids.length; i++) {
        result[ids[i]] = xOf(i, ids.length).clamp(0.0, 1.0);
      }
    }

    place('left', (index, _) => index * 0.28);
    place('center', (index, count) => 0.5 + (index - (count - 1) / 2) * 0.24);
    place('right', (index, count) => 1 - (count - 1 - index) * 0.16);
    return result;
  }

  static Map<String, String> _decodeStringMap(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String) '${entry.key}': entry.value as String,
      };
    } catch (e) {
      logError('Failed to decode string map setting: $e');
      return {};
    }
  }

  static Map<String, int> _decodeIntMap(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          '${entry.key}': switch (entry.value) {
            num value => value.toInt() == 1 ? 1 : 0,
            String value => value == '1' ? 1 : 0,
            bool value => value ? 1 : 0,
            _ => 0,
          },
      };
    } catch (e) {
      logError('Failed to decode int map setting: $e');
      return {};
    }
  }

  Future<void> setThemeMode(ThemeMode value) async {
    themeMode = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeMode, value.name);
  }

  /// Kept for backwards compatibility with older call sites.
  Future<void> setDarkMode(bool value) =>
      setThemeMode(value ? ThemeMode.dark : ThemeMode.light);

  Future<void> setDimScreenMode(DimScreenMode value) async {
    if (dimScreenMode == value) return;
    dimScreenMode = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDimScreenMode, value.name);
  }

  Future<void> setShowSeen(bool value) async {
    showSeen = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kShowSeen, value);
  }

  Future<void> setHideReposts(bool value) async {
    if (hideReposts == value) return;
    hideReposts = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideReposts, value);
  }

  Future<void> setHidePolls(bool value) async {
    if (hidePolls == value) return;
    hidePolls = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHidePolls, value);
  }

  Future<void> setImagesOnlyFeed(bool value) async {
    if (imagesOnlyFeed == value) return;
    imagesOnlyFeed = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kImagesOnlyFeed, value);
  }

  Future<void> setRepostRetention(RepostRetention value) async {
    if (repostRetention == value) return;
    repostRetention = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kRepostRetention, value.days);
  }

  Future<void> setAutoplayVideos(bool value) async {
    autoplayVideos = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoplay, value);
  }

  Future<void> setVideoSound(bool value) async {
    videoSound = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kVideoSound, value);
  }

  Future<void> setKeepVideoPlaying(bool value) async {
    keepVideoPlaying = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kKeepVideoPlaying, value);
  }

  Future<void> setDoubleTapFullscreen(bool value) async {
    doubleTapFullscreen = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDoubleTapFullscreen, value);
  }

  Future<void> setFullscreenOverlay(bool value) async {
    fullscreenOverlay = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kFullscreenOverlay, value);
  }

  Future<void> setSwipeNextPost(bool value) async {
    swipeNextPost = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSwipeNextPost, value);
  }

  Future<void> setGestureHaptics(bool value) async {
    gestureHaptics = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kGestureHaptics, value);
  }

  Future<void> setFollowThreadOnReply(bool value) async {
    followThreadOnReply = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kFollowThreadOnReply, value);
  }

  Future<void> setNestSubReplies(bool value) async {
    if (nestSubReplies == value) return;
    nestSubReplies = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kNestSubReplies, value);
  }

  Future<void> setPullToRefresh(bool value) async {
    pullToRefresh = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPullToRefresh, value);
  }

  Future<void> setAutoHideTabBar(bool value) async {
    autoHideTabBar = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoHideTabBar, value);
  }

  Future<void> setNotificationsOffAll(bool value) async {
    if (notificationsOffAll == value) return;
    notificationsOffAll = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kNotificationsOffAll, value);
  }

  Future<void> setNotificationOption(String id, bool value) async {
    if ((notificationOptions[id] ?? true) == value) return;
    notificationOptions[id] = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_kNotificationOptionPrefix$id', value);
  }

  Future<void> setPushNotificationData({
    required Map<String, String> types,
    required Map<String, int> settings,
  }) async {
    pushNotificationTypes = Map.of(types);
    pushNotificationSettings = Map.of(settings);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPushNotificationTypes,
      jsonEncode(pushNotificationTypes),
    );
    await prefs.setString(
      _kPushNotificationSettings,
      jsonEncode(pushNotificationSettings),
    );
  }

  Future<void> setPushNotificationSettings(Map<String, int> settings) async {
    pushNotificationSettings = Map.of(settings);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPushNotificationSettings,
      jsonEncode(pushNotificationSettings),
    );
  }

  Future<void> setPushNotificationBackup(Map<String, int> settings) async {
    pushNotificationBackup = Map.of(settings);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPushNotificationBackup,
      jsonEncode(pushNotificationBackup),
    );
  }

  Future<void> clearPushNotificationBackup() async {
    pushNotificationBackup = {};
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPushNotificationBackup);
  }

  /// Drops the per-account push settings and their backup, e.g. on logout.
  Future<void> clearPushNotificationServerData() async {
    pushNotificationTypes = {};
    pushNotificationSettings = {};
    pushNotificationBackup = {};
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPushNotificationTypes);
    await prefs.remove(_kPushNotificationSettings);
    await prefs.remove(_kPushNotificationBackup);
  }

  Future<void> setSafeBrowsing(bool value) async {
    if (safeBrowsing == value) return;
    safeBrowsing = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSafeBrowsing, value);
  }

  Future<void> setHideOffensiveComments(bool value) async {
    if (hideOffensiveComments == value) return;
    hideOffensiveComments = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideOffensiveComments, value);
  }

  /// Applies the account preferences returned by the 9GAG profile
  /// (`safeMode` / `offensiveMode`). Cloud values replace the locally cached
  /// ones so the toggles always reflect the signed-in profile.
  Future<void> applyAccountContentPreferences({
    required bool safeMode,
    required bool offensiveMode,
  }) async {
    final changed =
        safeBrowsing != safeMode || hideOffensiveComments != offensiveMode;
    safeBrowsing = safeMode;
    hideOffensiveComments = offensiveMode;
    if (changed) notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSafeBrowsing, safeMode);
    await prefs.setBool(_kHideOffensiveComments, offensiveMode);
  }

  Future<void> togglePinnedInterest(String tag) async {
    if (!pinnedInterests.remove(tag)) pinnedInterests.add(tag);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kPinnedInterests, pinnedInterests.toList());
  }

  /// Adds a user-defined interest. Returns false when the value is empty or
  /// already in the custom list (case-insensitive).
  Future<bool> addCustomInterest(String interest) async {
    final value = cleanCustomInterest(interest);
    if (value.isEmpty) return false;
    final lower = normalizeInterest(value);
    if (customInterests.any((tag) => normalizeInterest(tag) == lower)) {
      return false;
    }
    customInterests.add(value);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kCustomInterests, customInterests);
    return true;
  }

  /// Removes an interest added by the user and unpins it when it was pinned.
  Future<void> removeCustomInterest(String interest) async {
    final lower = normalizeInterest(interest);
    final before = customInterests.length;
    customInterests.removeWhere((tag) => normalizeInterest(tag) == lower);
    if (customInterests.length == before) return;
    pinnedInterests.removeWhere((tag) => normalizeInterest(tag) == lower);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kCustomInterests, customInterests);
    await prefs.setStringList(_kPinnedInterests, pinnedInterests.toList());
  }

  Future<void> setBlockedTitles(Iterable<String> titles) async {
    final next = titles
        .map((word) => word.trim())
        .where((word) => word.isNotEmpty)
        .toSet();
    if (setEquals(next, blockedTitles)) return;
    blockedTitles
      ..clear()
      ..addAll(next);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBlockedTitles, blockedTitles.toList()..sort());
  }

  Future<void> blockTitle(String title) async {
    final value = title.trim();
    if (value.isEmpty) return;
    final lower = value.toLowerCase();
    if (blockedTitles.any((word) => word.toLowerCase() == lower)) return;
    blockedTitles.add(value);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBlockedTitles, blockedTitles.toList()..sort());
  }

  Future<void> unblockTitle(String title) async {
    final lower = title.trim().toLowerCase();
    if (lower.isEmpty) return;
    final before = blockedTitles.length;
    blockedTitles.removeWhere((word) => word.toLowerCase() == lower);
    if (blockedTitles.length == before) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBlockedTitles, blockedTitles.toList()..sort());
  }

  Future<void> setBlockedInterests(Iterable<String> interests) async {
    final next = interests
        .map(normalizeInterest)
        .where((interest) => interest.isNotEmpty)
        .toSet();
    if (setEquals(next, blockedInterests)) return;
    blockedInterests
      ..clear()
      ..addAll(next);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kBlockedInterests,
      blockedInterests.toList()..sort(),
    );
  }

  Future<void> blockInterest(String interest) async {
    final value = normalizeInterest(interest);
    if (value.isEmpty || !blockedInterests.add(value)) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kBlockedInterests,
      blockedInterests.toList()..sort(),
    );
  }

  Future<void> unblockInterest(String interest) async {
    final value = normalizeInterest(interest);
    if (!blockedInterests.remove(value)) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kBlockedInterests,
      blockedInterests.toList()..sort(),
    );
  }

  Future<void> setBlockedTags(Iterable<String> tags) async {
    final next = tags.map(normalizeTag).where((tag) => tag.isNotEmpty).toSet();
    if (setEquals(next, blockedTags)) return;
    blockedTags
      ..clear()
      ..addAll(next);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBlockedTags, blockedTags.toList()..sort());
  }

  Future<void> blockTag(String tag) async {
    final normalized = normalizeTag(tag);
    if (normalized.isEmpty || !blockedTags.add(normalized)) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBlockedTags, blockedTags.toList()..sort());
  }

  Future<void> unblockTag(String tag) async {
    final normalized = normalizeTag(tag);
    if (!blockedTags.remove(normalized)) return;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBlockedTags, blockedTags.toList()..sort());
  }

  Future<void> setActionVisible(String id, bool value) async {
    actionVisible[id] = value;
    actionConfigVersion++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_kActionVisiblePrefix$id', value);
  }

  Future<void> setActionX(String id, double value) async {
    final x = value.clamp(0.0, 1.0);
    actionX[id] = x;
    actionConfigVersion++;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('$_kActionXPrefix$id', x);
    await prefs.remove('$_kActionYPrefix$id');
  }

  Future<void> resetPostActions() async {
    final prefs = await SharedPreferences.getInstance();
    for (final spec in specs.postActionSpecs) {
      actionVisible[spec.id] = true;
      final x = _defaultActionX[spec.id]!;
      actionX[spec.id] = x;
      await prefs.setBool('$_kActionVisiblePrefix${spec.id}', true);
      await prefs.setDouble('$_kActionXPrefix${spec.id}', x);
      await prefs.remove('$_kActionYPrefix${spec.id}');
      await prefs.remove('$_kActionSlotPrefix${spec.id}');
    }
    actionConfigVersion++;
    notifyListeners();
  }
}
