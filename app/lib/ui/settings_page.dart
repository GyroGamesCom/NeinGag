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
import 'push_notifications_page.dart';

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
    // the profile settings open; the cached values show immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().refreshCloudContentSettings();
    });
  }

  Future<void> _updateContentSetting(
    BuildContext context,
    Future<void> Function() update,
    String label,
  ) async {
    try {
      await update();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Could not update $label: $e')),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _Header('Appearance'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('Light'),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('Dark'),
                ),
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('Auto'),
                ),
              ],
              selected: {app.settings.themeMode},
              onSelectionChanged: (selection) =>
                  app.setThemeMode(selection.first),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Auto follows your phone’s light/dark appearance.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const AppIconPicker(
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Divider(), _Header('App icon')],
            ),
          ),
          const Divider(),
          const _Header('Dim screen'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SegmentedButton<DimScreenMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: DimScreenMode.off,
                  icon: Icon(Icons.bedtime_outlined),
                  label: Text('Off'),
                ),
                ButtonSegment(
                  value: DimScreenMode.on,
                  icon: Icon(Icons.bedtime),
                  label: Text('On'),
                ),
                ButtonSegment(
                  value: DimScreenMode.automatic,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('Auto'),
                ),
              ],
              selected: {app.settings.dimScreenMode},
              onSelectionChanged: (selection) =>
                  app.setDimScreenMode(selection.first),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Dims the whole app with a dark overlay to ease eye strain. Auto dims whenever dark mode is active, including the automatic theme. The moon button in the top bar toggles it while dark mode is on.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const Divider(),
          const _Header('Media'),
          SwitchListTile(
            title: const Text('Autoplay videos'),
            subtitle: const Text(
              'Videos start as they scroll into view. The first video after opening the app needs one tap.',
            ),
            value: app.settings.autoplayVideos,
            onChanged: app.setAutoplayVideos,
          ),
          SwitchListTile(
            title: const Text('Keep playing while reading comments'),
            subtitle: const Text(
              'Video keeps running when you scroll or tap the comments below it. In the comments-only view it pauses until the video is visible again.',
            ),
            value: app.settings.keepVideoPlaying,
            onChanged: app.setKeepVideoPlaying,
          ),
          SwitchListTile(
            title: const Text('Double-tap photos for fullscreen'),
            subtitle: const Text(
              'Double-tap a photo to open it zoomed in; double-tap again to return to the feed.',
            ),
            value: app.settings.doubleTapFullscreen,
            onChanged: app.setDoubleTapFullscreen,
          ),
          SwitchListTile(
            title: const Text('Show overlay in fullscreen media'),
            subtitle: const Text(
              'Shows the back arrow and post title over fullscreen photos, videos and GIFs.',
            ),
            value: app.settings.fullscreenOverlay,
            onChanged: app.setFullscreenOverlay,
          ),
          SwitchListTile(
            title: const Text('Swipe left for the next post'),
            subtitle: const Text(
              'In fullscreen photos, videos and GIFs, swipe left to open the next post.',
            ),
            value: app.settings.swipeNextPost,
            onChanged: app.setSwipeNextPost,
          ),
          const Divider(),
          const _Header('Comments'),
          SwitchListTile(
            title: const Text('Follow thread on reply'),
            subtitle: const Text(
              'When you post a comment or reply, follow that thread and get notified about new replies. Turn off to stop auto-following.',
            ),
            value: app.settings.followThreadOnReply,
            onChanged: app.setFollowThreadOnReply,
          ),
          const Divider(),
          const _Header('Notifications'),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Push notifications'),
            subtitle: Text(
              app.settings.notificationsOffAll
                  ? 'All push notifications are off'
                  : 'Choose which notifications and reminders you receive',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PushNotificationsPage()),
            ),
          ),
          const Divider(),
          const _Header('Feed'),
          SwitchListTile(
            title: const Text('Pull down to refresh'),
            subtitle: const Text(
              'Drag down at the top of a feed to load fresh posts.',
            ),
            value: app.settings.pullToRefresh,
            onChanged: app.setPullToRefresh,
          ),
          SwitchListTile(
            title: const Text('Hide menu while scrolling'),
            subtitle: const Text(
              'The floating top bar and the bottom menu slide away together when you scroll down and come back after the feed moves up about 30% of the screen (or reaches the top). The feed itself does not move.',
            ),
            value: app.settings.autoHideTabBar,
            onChanged: app.setAutoHideTabBar,
          ),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Post buttons'),
            subtitle: const Text(
              'Move upvote, downvote, comments, bookmark and browser buttons',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const PostActionsPage())),
          ),
          SwitchListTile(
            title: const Text('Show seen posts'),
            subtitle: const Text(
              'When off, posts you already scrolled past are hidden on refresh',
            ),
            value: app.settings.showSeen,
            onChanged: app.setShowSeen,
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Clear image cache'),
            subtitle: const Text(
              'Frees cached thumbnails. Images download again when needed.',
            ),
            onTap: () async {
              await app.clearImageCache();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Image cache cleared')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: const Text('Clear seen history'),
            subtitle: const Text(
              'Your feed will show previously seen posts again',
            ),
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Clear seen history?'),
                  content: const Text(
                    'This only removes the local seen-post cache.',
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
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Seen history cleared')),
                  );
                }
              }
            },
          ),
          const Divider(),
          const _Header('Contents you see'),
          SwitchListTile(
            title: const Text('Safe browsing mode'),
            subtitle: const Text(
              'Hides sensitive (NSFW) posts from feeds. Synced with your 9GAG profile when signed in.',
            ),
            value: app.settings.safeBrowsing,
            onChanged: (value) => _updateContentSetting(
              context,
              () => app.setSafeBrowsing(value),
              'Safe browsing mode',
            ),
          ),
          SwitchListTile(
            title: const Text('Hide offensive comments'),
            subtitle: const Text(
              'Masks comments 9GAG flags as offensive until you tap to show them. Synced with your 9GAG profile when signed in.',
            ),
            value: app.settings.hideOffensiveComments,
            onChanged: (value) => _updateContentSetting(
              context,
              () => app.setHideOffensiveComments(value),
              'Hide offensive comments',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.title),
            title: const Text('Blocked titles'),
            subtitle: Text(
              app.settings.blockedTitles.isEmpty
                  ? 'No blocked titles'
                  : '${app.settings.blockedTitles.length} hidden from post titles',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const BlockedTitlesPage()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.interests_outlined),
            title: const Text('Blocked interests'),
            subtitle: Text(
              app.settings.blockedInterests.isEmpty
                  ? 'No blocked interests'
                  : '${app.settings.blockedInterests.length} hidden from feeds',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const BlockedInterestsPage()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('Blocked tags'),
            subtitle: Text(
              app.settings.blockedTags.isEmpty
                  ? 'No blocked tags'
                  : '${app.settings.blockedTags.length} hidden from feeds',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const BlockedTagsPage())),
          ),
          ListTile(
            leading: const Icon(Icons.person_off_outlined),
            title: const Text('Blocked users'),
            subtitle: Text(
              app.isLoggedIn
                  ? 'People whose posts are hidden from your feeds'
                  : 'Log in to manage blocked users',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const BlockedUsersPage())),
          ),
          const Divider(),
          const _Header('Account'),
          ListTile(
            leading: Icon(app.isLoggedIn ? Icons.person : Icons.login),
            title: Text(
              app.isLoggedIn
                  ? 'Signed in as ${app.user!.handle}'
                  : 'Browsing as guest',
            ),
            trailing: TextButton(
              onPressed: () async {
                if (app.isLoggedIn) {
                  await app.logout();
                } else {
                  Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const LoginPage()));
                }
              },
              child: Text(app.isLoggedIn ? 'Log out' : 'Log in'),
            ),
          ),
          const Divider(),
          const _Header('About'),
          const ListTile(
            leading: SizedBox(
              width: 32,
              child: Center(child: CatLogo(size: 26)),
            ),
            title: Text('NeinGag'),
            subtitle: Text('A minimal, ad-free feed client.'),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
