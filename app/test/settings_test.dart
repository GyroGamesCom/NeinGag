import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('uses horizontal default positions', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    expect(settings.actionXFor('up'), 0.0);
    expect(settings.actionXFor('down'), 0.28);
    expect(settings.actionXFor('comments'), 0.56);
    expect(settings.actionXFor('save'), 0.84);
    expect(settings.actionXFor('browser'), 1.0);
  });

  test('persists dragged positions', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    await settings.setActionX('save', 0.42);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.actionXFor('save'), 0.42);
    expect(reloaded.isActionVisible('save'), isTrue);
  });

  test('horizontal position wins over a leftover vertical value', () async {
    SharedPreferences.setMockInitialValues({
      'setting_action_pos_x_up': 0.3,
      'setting_action_pos_y_up': 0.9,
    });
    final settings = SettingsStore();
    await settings.load();

    expect(settings.actionXFor('up'), 0.3);
  });

  test('saving a horizontal position drops the old vertical key', () async {
    SharedPreferences.setMockInitialValues({'setting_action_pos_y_up': 0.9});
    final settings = SettingsStore();
    await settings.load();

    await settings.setActionX('up', 0.4);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('setting_action_pos_y_up'), isNull);
  });

  test('migrates old slot choices to horizontal positions', () async {
    SharedPreferences.setMockInitialValues({
      'setting_action_slot_up': 'center',
    });
    final settings = SettingsStore();
    await settings.load();

    expect(settings.actionXFor('up'), 0.5);
    expect(settings.actionXFor('down'), 0.0);
    expect(settings.actionXFor('comments'), 0.28);
  });

  test('reset restores defaults and visibility', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    await settings.setActionX('up', 0.9);
    await settings.setActionVisible('up', false);
    await settings.resetPostActions();

    expect(settings.actionXFor('up'), 0.0);
    expect(settings.isActionVisible('up'), isTrue);
  });

  test('auto-hiding the tab bar is on by default and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.autoHideTabBar, isTrue);

    await settings.setAutoHideTabBar(false);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.autoHideTabBar, isFalse);
  });

  test('video sound is off by default and persists when turned on', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.videoSound, isFalse);

    await settings.setVideoSound(true);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.videoSound, isTrue);
  });

  test('dim screen is automatic by default and follows dark mode', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    expect(settings.dimScreenMode, DimScreenMode.automatic);
    expect(settings.dimScreenActive(false), isFalse);
    expect(settings.dimScreenActive(true), isTrue);

    await settings.setDimScreenMode(DimScreenMode.on);
    expect(settings.dimScreenActive(false), isTrue);

    await settings.setDimScreenMode(DimScreenMode.off);
    expect(settings.dimScreenActive(true), isFalse);

    await settings.setDimScreenMode(DimScreenMode.automatic);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.dimScreenMode, DimScreenMode.automatic);
    expect(reloaded.dimScreenActive(true), isTrue);
  });

  test('fullscreen overlay is off by default and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.fullscreenOverlay, isFalse);

    await settings.setFullscreenOverlay(true);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.fullscreenOverlay, isTrue);
  });

  test('repost hiding is on by default with 90 day memory', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    expect(settings.hideReposts, isTrue);
    expect(settings.repostRetention, RepostRetention.days90);
  });

  test('poll hiding is on by default and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.hidePolls, isTrue);

    await settings.setHidePolls(false);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.hidePolls, isFalse);
  });

  test('repost hiding and retention persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    await settings.setHideReposts(false);
    await settings.setRepostRetention(RepostRetention.year1);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.hideReposts, isFalse);
    expect(reloaded.repostRetention, RepostRetention.year1);
  });

  test('unknown stored retention falls back to 90 days', () async {
    SharedPreferences.setMockInitialValues({
      'setting_repost_retention_days': 123,
    });
    final settings = SettingsStore();
    await settings.load();

    expect(settings.repostRetention, RepostRetention.days90);
  });

  test('blocked tags are stored lowercase and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.blockedTags, isEmpty);

    await settings.blockTag('Politics');
    expect(settings.isTagBlocked('politics'), isTrue);
    expect(settings.isTagBlocked('POLITICS'), isTrue);
    expect(settings.isTagBlocked('funny'), isFalse);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.blockedTags, {'politics'});
    expect(reloaded.isTagBlocked('Politics'), isTrue);

    await reloaded.unblockTag('POLITICS');
    expect(reloaded.isTagBlocked('politics'), isFalse);
  });

  test('blocked titles match case-insensitively and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.blockedTitles, isEmpty);

    await settings.blockTitle('Spoiler');
    expect(settings.hasBlockedTitle('A huge SPOILER inside'), isTrue);
    expect(settings.hasBlockedTitle('Nothing here'), isFalse);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.blockedTitles, {'Spoiler'});

    await reloaded.unblockTitle('spoiler');
    expect(reloaded.hasBlockedTitle('A huge SPOILER inside'), isFalse);
  });

  test('blocked interests are stored lowercase and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.blockedInterests, isEmpty);

    await settings.blockInterest('Politics');
    expect(settings.isInterestBlocked('politics'), isTrue);
    expect(settings.isInterestBlocked('POLITICS'), isTrue);
    expect(settings.isInterestBlocked('funny'), isFalse);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.blockedInterests, {'politics'});

    await reloaded.unblockInterest('POLITICS');
    expect(reloaded.isInterestBlocked('politics'), isFalse);
  });

  test('custom interests are cleaned, deduplicated and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.customInterests, isEmpty);

    expect(await settings.addCustomInterest(' #GTA 6 '), isTrue);
    expect(settings.customInterests, ['GTA6']);
    expect(await settings.addCustomInterest('gta6'), isFalse);
    expect(await settings.addCustomInterest('   '), isFalse);

    await settings.togglePinnedInterest('GTA6');
    expect(settings.pinnedInterests, {'GTA6'});

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.customInterests, ['GTA6']);
    expect(reloaded.pinnedInterests, {'GTA6'});

    await reloaded.removeCustomInterest('gta6');
    expect(reloaded.customInterests, isEmpty);
    expect(reloaded.pinnedInterests, isEmpty);

    final after = SettingsStore();
    await after.load();
    expect(after.customInterests, isEmpty);
    expect(after.pinnedInterests, isEmpty);
  });

  test('replacing blocked tags keeps the set sorted and lowercase', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    await settings.setBlockedTags(['Politics', 'funny', ' politics ']);
    expect(settings.blockedTags, {'politics', 'funny'});
  });

  test('swipe-for-next-post is off by default and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.swipeNextPost, isFalse);

    await settings.setSwipeNextPost(true);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.swipeNextPost, isTrue);
  });

  test('gesture haptics are off by default and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.gestureHaptics, isFalse);

    await settings.setGestureHaptics(true);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.gestureHaptics, isTrue);
  });

  test('follow-thread-on-reply is on by default and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.followThreadOnReply, isTrue);

    await settings.setFollowThreadOnReply(false);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.followThreadOnReply, isFalse);
  });

  test('nested sub-replies are on by default and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.nestSubReplies, isTrue);

    await settings.setNestSubReplies(false);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.nestSubReplies, isFalse);
  });

  test('content toggles use the original guest defaults and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.safeBrowsing, isFalse);
    expect(settings.hideOffensiveComments, isTrue);

    await settings.setSafeBrowsing(true);
    await settings.setHideOffensiveComments(false);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.safeBrowsing, isTrue);
    expect(reloaded.hideOffensiveComments, isFalse);
  });

  test(
    'account content preferences replace and persist local values',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsStore();
      await settings.load();

      await settings.applyAccountContentPreferences(
        safeMode: true,
        offensiveMode: false,
      );

      expect(settings.safeBrowsing, isTrue);
      expect(settings.hideOffensiveComments, isFalse);

      final reloaded = SettingsStore();
      await reloaded.load();
      expect(reloaded.safeBrowsing, isTrue);
      expect(reloaded.hideOffensiveComments, isFalse);
    },
  );

  test('notification reminders are on by default and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    expect(settings.notificationsOffAll, isFalse);
    for (final spec in notificationSettingSpecs) {
      expect(settings.isNotificationOptionEnabled(spec.id), isTrue);
    }

    await settings.setNotificationOption('streak', false);
    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.isNotificationOptionEnabled('streak'), isFalse);
    expect(reloaded.isNotificationOptionEnabled('upload_reminder'), isTrue);
  });

  test(
    'turn off all masks choices and restores them when turned off',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsStore();
      await settings.load();

      await settings.setNotificationOption('new_posts', false);
      await settings.setNotificationsOffAll(true);

      expect(settings.isNotificationOptionEnabled('upload_reminder'), isFalse);
      expect(settings.isNotificationOptionEnabled('new_posts'), isFalse);
      expect(settings.enabledNotificationOptionCount, 0);

      final reloaded = SettingsStore();
      await reloaded.load();
      expect(reloaded.notificationsOffAll, isTrue);
      expect(reloaded.isNotificationOptionEnabled('upload_reminder'), isFalse);

      await reloaded.setNotificationsOffAll(false);
      expect(reloaded.isNotificationOptionEnabled('upload_reminder'), isTrue);
      expect(reloaded.isNotificationOptionEnabled('new_posts'), isFalse);
    },
  );

  test('images & GIFs only mode is off by default and stays silent', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();
    expect(settings.imagesOnlyFeed, isFalse);

    await settings.setVideoSound(true);
    expect(settings.playVideoSound, isTrue);

    await settings.setImagesOnlyFeed(true);
    expect(settings.playVideoSound, isFalse);

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.imagesOnlyFeed, isTrue);
    expect(reloaded.videoSound, isTrue);
    expect(reloaded.playVideoSound, isFalse);

    await reloaded.setImagesOnlyFeed(false);
    expect(reloaded.playVideoSound, isTrue);
  });

  test('push notification server data and backup persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore();
    await settings.load();

    await settings.setPushNotificationData(
      types: {'COMMENT': 'Comments', 'UPVOTE': 'Upvotes'},
      settings: {'COMMENT': 1, 'UPVOTE': 0},
    );
    await settings.setPushNotificationBackup({'COMMENT': 1, 'UPVOTE': 1});

    final reloaded = SettingsStore();
    await reloaded.load();
    expect(reloaded.pushNotificationTypes, {
      'COMMENT': 'Comments',
      'UPVOTE': 'Upvotes',
    });
    expect(reloaded.pushNotificationSettings, {'COMMENT': 1, 'UPVOTE': 0});
    expect(reloaded.pushNotificationBackup, {'COMMENT': 1, 'UPVOTE': 1});

    await reloaded.clearPushNotificationServerData();
    expect(reloaded.pushNotificationTypes, isEmpty);
    expect(reloaded.pushNotificationSettings, isEmpty);
    expect(reloaded.pushNotificationBackup, isEmpty);
  });
}
