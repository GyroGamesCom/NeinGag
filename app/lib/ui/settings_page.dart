import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';
import '../state/app_state.dart';
import 'app_icon_picker.dart';
import 'blocked_interests_page.dart';
import 'blocked_tags_page.dart';
import 'blocked_titles_page.dart';
import 'blocked_users_page.dart';
import 'cat_logo.dart';
import 'login_page.dart';
import 'post_actions_page.dart';
import 'profile/profile_page.dart';
import 'push_notifications_page.dart';
import 'settings/settings_widgets.dart';
import 'widgets.dart';

// Icon tile colours, one per area, so sections are easy to scan.
const _cAppearance = Color(0xFF5E5CE6);
const _cDim = Color(0xFF3A3A8C);
const _cMedia = Color(0xFFFF375F);
const _cFeed = Color(0xFFFF9F0A);
const _cComments = Color(0xFF30B0C7);
const _cNotify = Color(0xFFFF453A);
const _cSafety = Color(0xFF34C759);
const _cBlock = Color(0xFF8E8E93);
const _cStorage = Color(0xFF0A84FF);

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    // Pull the account's Safe browsing / Hide offensive comments values when
    // the settings open; the cached values show immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().refreshCloudContentSettings();
    });
  }

  Future<void> _updateContentSetting(
    Future<void> Function() update,
    String label,
  ) async {
    try {
      await update();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Could not update $label: $e')),
          );
      }
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickRepostRetention(AppState app) async {
    final selected = await showDialog<RepostRetention>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return SimpleDialog(
          title: const Text('Remember reposts for'),
          children: [
            for (final option in RepostRetention.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, option),
                child: Row(
                  children: [
                    Expanded(child: Text(option.label)),
                    if (option == app.settings.repostRetention)
                      Icon(
                        Icons.check_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
    if (selected != null) await app.setRepostRetention(selected);
  }

  Future<void> _clearSeen(AppState app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear seen history?'),
        content: const Text(
          'Posts you already scrolled past and remembered reposts will show up in your feeds again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await app.clearSeen();
      if (mounted) _toast('Seen history cleared');
    }
  }

  String _count(int n, String none) => n == 0 ? none : '$n';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar.large(title: Text('Settings')),
          SliverList.list(
            children: [
              _AccountHeader(
                app: app,
                onTap: () => _push(
                  app.isLoggedIn ? const ProfilePage() : const LoginPage(),
                ),
              ),

              // Appearance.
              SettingsSection(
                title: 'Appearance',
                footer:
                    'Dim screen adds a dark overlay for night reading. Auto '
                    'dims while dark mode is on; the moon in the top bar '
                    'toggles it.',
                children: [
                  SettingsSegments<ThemeMode>(
                    label: const SettingsLabel(
                      icon: Icons.palette_outlined,
                      color: _cAppearance,
                      title: 'Theme',
                    ),
                    selected: s.themeMode,
                    onChanged: app.setThemeMode,
                    choices: const [
                      SettingsChoice(
                        ThemeMode.light,
                        'Light',
                        Icons.light_mode_outlined,
                      ),
                      SettingsChoice(
                        ThemeMode.dark,
                        'Dark',
                        Icons.dark_mode_outlined,
                      ),
                      SettingsChoice(
                        ThemeMode.system,
                        'Auto',
                        Icons.brightness_auto_outlined,
                      ),
                    ],
                  ),
                  SettingsSegments<DimScreenMode>(
                    label: const SettingsLabel(
                      icon: Icons.bedtime_rounded,
                      color: _cDim,
                      title: 'Dim screen',
                    ),
                    selected: s.dimScreenMode,
                    onChanged: app.setDimScreenMode,
                    choices: const [
                      SettingsChoice(
                        DimScreenMode.off,
                        'Off',
                        Icons.bedtime_off_outlined,
                      ),
                      SettingsChoice(
                        DimScreenMode.on,
                        'On',
                        Icons.bedtime_outlined,
                      ),
                      SettingsChoice(
                        DimScreenMode.automatic,
                        'Auto',
                        Icons.brightness_auto_outlined,
                      ),
                    ],
                  ),
                ],
              ),
              AppIconPicker(
                frame: (picker) => SettingsSection(
                  title: 'App icon',
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: picker,
                    ),
                  ],
                ),
              ),

              // Feed.
              SettingsSection(
                title: 'Feed',
                footer:
                    'Repost detection compares post thumbnails on this device. '
                    'Repost memory applies to posts you scroll past in your feeds.',
                children: [
                  SettingsSwitch(
                    icon: Icons.refresh_rounded,
                    color: _cFeed,
                    title: 'Pull to refresh',
                    value: s.pullToRefresh,
                    onChanged: app.setPullToRefresh,
                  ),
                  SettingsSwitch(
                    icon: Icons.unfold_less_rounded,
                    color: _cFeed,
                    title: 'Hide bars while scrolling',
                    value: s.autoHideTabBar,
                    onChanged: app.setAutoHideTabBar,
                  ),
                  SettingsSwitch(
                    icon: Icons.done_all_rounded,
                    color: _cFeed,
                    title: 'Show seen posts',
                    value: s.showSeen,
                    onChanged: app.setShowSeen,
                  ),
                  SettingsSwitch(
                    icon: Icons.repeat_rounded,
                    color: _cFeed,
                    title: 'Hide reposts',
                    subtitle: "Skip memes you've already seen from other users",
                    value: s.hideReposts,
                    onChanged: app.setHideReposts,
                  ),
                  SettingsSwitch(
                    icon: Icons.poll_outlined,
                    color: _cFeed,
                    title: 'Hide polls',
                    subtitle: 'Skip poll posts in feeds',
                    value: s.hidePolls,
                    onChanged: app.setHidePolls,
                  ),
                  SettingsSwitch(
                    icon: Icons.image_outlined,
                    color: _cFeed,
                    title: 'Images & GIFs only',
                    subtitle: 'Hide videos and keep playback silent',
                    value: s.imagesOnlyFeed,
                    onChanged: app.setImagesOnlyFeed,
                  ),
                  SettingsLink(
                    icon: Icons.hourglass_bottom_rounded,
                    color: _cFeed,
                    title: 'Repost memory',
                    subtitle: 'How long seen memes are remembered',
                    value: s.repostRetention.label,
                    onTap: () => _pickRepostRetention(app),
                  ),
                  SettingsLink(
                    icon: Icons.tune_rounded,
                    color: _cFeed,
                    title: 'Post buttons',
                    onTap: () => _push(const PostActionsPage()),
                  ),
                ],
              ),

              // Media.
              SettingsSection(
                title: 'Media',
                children: [
                  SettingsSwitch(
                    icon: Icons.play_arrow_rounded,
                    color: _cMedia,
                    title: 'Autoplay videos',
                    value: s.autoplayVideos,
                    onChanged: app.setAutoplayVideos,
                  ),
                  SettingsSwitch(
                    icon: s.videoSound
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                    color: _cMedia,
                    title: 'Video sound',
                    subtitle: 'Play audio from videos',
                    value: s.videoSound,
                    onChanged: app.setVideoSound,
                  ),
                  SettingsSwitch(
                    icon: Icons.slideshow_rounded,
                    color: _cMedia,
                    title: 'Keep playing in comments',
                    value: s.keepVideoPlaying,
                    onChanged: app.setKeepVideoPlaying,
                  ),
                  SettingsSwitch(
                    icon: Icons.zoom_out_map_rounded,
                    color: _cMedia,
                    title: 'Double-tap to zoom',
                    subtitle: 'Pictures only; on videos it pauses',
                    value: s.doubleTapFullscreen,
                    onChanged: app.setDoubleTapFullscreen,
                  ),
                  SettingsSwitch(
                    icon: Icons.layers_outlined,
                    color: _cMedia,
                    title: 'Fullscreen overlay',
                    subtitle: 'Title, back button and video controls',
                    value: s.fullscreenOverlay,
                    onChanged: app.setFullscreenOverlay,
                  ),
                  SettingsSwitch(
                    icon: Icons.swipe_left_rounded,
                    color: _cMedia,
                    title: 'Swipe for next post',
                    subtitle: 'Swipe left in the post viewer',
                    value: s.swipeNextPost,
                    onChanged: app.setSwipeNextPost,
                  ),
                  SettingsSwitch(
                    icon: Icons.vibration_rounded,
                    color: _cMedia,
                    title: 'Gesture haptics',
                    subtitle: 'Vibrate when swiping in the post viewer',
                    value: s.gestureHaptics,
                    onChanged: app.setGestureHaptics,
                  ),
                ],
              ),

              // Comments & notifications.
              SettingsSection(
                title: 'Comments & notifications',
                footer:
                    'Nested replies are grouped by the @name a reply starts '
                    'with. Posting still follows 9GAG\'s two-level threads.',
                children: [
                  SettingsSwitch(
                    icon: Icons.forum_outlined,
                    color: _cComments,
                    title: 'Follow thread on reply',
                    subtitle: 'Get notified about new replies',
                    value: s.followThreadOnReply,
                    onChanged: app.setFollowThreadOnReply,
                  ),
                  SettingsSwitch(
                    icon: Icons.account_tree_outlined,
                    color: _cComments,
                    title: 'Nest sub-replies',
                    subtitle: 'Group replies under the person they answer',
                    value: s.nestSubReplies,
                    onChanged: app.setNestSubReplies,
                  ),
                  SettingsLink(
                    icon: Icons.notifications_rounded,
                    color: _cNotify,
                    title: 'Push notifications',
                    value: s.notificationsOffAll ? 'Off' : null,
                    onTap: () => _push(const PushNotificationsPage()),
                  ),
                ],
              ),

              // Content.
              SettingsSection(
                title: 'Content',
                footer:
                    'Safe browsing and offensive comments sync with your '
                    '9GAG account when signed in.',
                children: [
                  SettingsSwitch(
                    icon: Icons.shield_outlined,
                    color: _cSafety,
                    title: 'Safe browsing',
                    subtitle: 'Hide NSFW posts',
                    value: s.safeBrowsing,
                    onChanged: (v) => _updateContentSetting(
                      () => app.setSafeBrowsing(v),
                      'Safe browsing mode',
                    ),
                  ),
                  SettingsSwitch(
                    icon: Icons.visibility_off_outlined,
                    color: _cSafety,
                    title: 'Hide offensive comments',
                    value: s.hideOffensiveComments,
                    onChanged: (v) => _updateContentSetting(
                      () => app.setHideOffensiveComments(v),
                      'Hide offensive comments',
                    ),
                  ),
                  SettingsLink(
                    icon: Icons.title_rounded,
                    color: _cBlock,
                    title: 'Blocked titles',
                    value: _count(s.blockedTitles.length, 'None'),
                    onTap: () => _push(const BlockedTitlesPage()),
                  ),
                  SettingsLink(
                    icon: Icons.interests_outlined,
                    color: _cBlock,
                    title: 'Blocked interests',
                    value: _count(s.blockedInterests.length, 'None'),
                    onTap: () => _push(const BlockedInterestsPage()),
                  ),
                  SettingsLink(
                    icon: Icons.tag_rounded,
                    color: _cBlock,
                    title: 'Blocked tags',
                    value: _count(s.blockedTags.length, 'None'),
                    onTap: () => _push(const BlockedTagsPage()),
                  ),
                  SettingsLink(
                    icon: Icons.person_off_outlined,
                    color: _cBlock,
                    title: 'Blocked users',
                    value: app.isLoggedIn ? null : 'Log in',
                    onTap: () => _push(const BlockedUsersPage()),
                  ),
                ],
              ),

              // Storage.
              SettingsSection(
                title: 'Storage',
                children: [
                  SettingsLink(
                    icon: Icons.photo_library_outlined,
                    color: _cStorage,
                    title: 'Clear image cache',
                    showChevron: false,
                    onTap: () async {
                      await app.clearImageCache();
                      if (mounted) _toast('Image cache cleared');
                    },
                  ),
                  SettingsLink(
                    icon: Icons.history_toggle_off_rounded,
                    color: _cStorage,
                    title: 'Clear seen history',
                    showChevron: false,
                    destructive: true,
                    onTap: () => _clearSeen(app),
                  ),
                ],
              ),

              if (app.isLoggedIn)
                SettingsSection(
                  children: [
                    SettingsLink(
                      icon: Icons.logout_rounded,
                      color: dark
                          ? const Color(0xFF48484A)
                          : const Color(0xFFAEAEB2),
                      title: 'Log out',
                      showChevron: false,
                      destructive: true,
                      onTap: app.logout,
                    ),
                  ],
                ),

              const _AboutFooter(),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.app, required this.onTap});

  final AppState app;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loggedIn = app.isLoggedIn;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                AppAvatar(user: app.user, radius: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loggedIn ? app.user!.handle : 'Guest',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loggedIn
                            ? 'Profile, posts and comments'
                            : 'Log in to vote and comment',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (loggedIn)
                  Icon(Icons.chevron_right_rounded, color: scheme.outline)
                else
                  FilledButton(onPressed: onTap, child: const Text('Log in')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutFooter extends StatelessWidget {
  const _AboutFooter();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        children: [
          const CatLogo(size: 30),
          const SizedBox(height: 8),
          const Text(
            'NeinGag',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            'A minimal, ad-free feed client.',
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
