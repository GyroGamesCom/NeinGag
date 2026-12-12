import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../settings_page.dart';
import '../widgets.dart';
import 'profile_comments_feed.dart';
import 'profile_feed.dart';
import 'profile_header.dart';

/// Shows the signed-in user's profile, or another 9GAGGER's public profile
/// when [user] is provided.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.user});

  final AppUser? user;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with SingleTickerProviderStateMixin {
  late final bool _isSelf;
  late final TabController _tabs;
  AppUser? _profile;
  bool _loading = true;
  String? _error;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    final target = widget.user;
    final me = app.user;
    _isSelf =
        target == null ||
        (target.accountId.isNotEmpty &&
            me != null &&
            target.accountId == me.accountId);
    _profile = target ?? me;
    _tabs = TabController(length: _isSelf ? 4 : 3, vsync: this);
    _tabs.addListener(_onTabChanged);
    _load();
  }

  void _onTabChanged() {
    if (!mounted || _tabIndex == _tabs.index) return;
    setState(() => _tabIndex = _tabs.index);
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final base = _profile;
    if (base == null || (_isSelf && base.isGuest)) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final loaded = await app.api.userProfile(
        accountId: base.accountId,
        userId: base.userId,
        loginName: base.loginName,
      );
      if (mounted && loaded != null) setState(() => _profile = loaded);
    } catch (e) {
      // A partial user object from the feed is still enough to show the
      // header; only surface the failure when there is nothing else to show.
      if (mounted && base.userId.isEmpty) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    if (_isSelf && (profile == null || profile.isGuest)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const EmptyState(
          icon: Icons.person_outline,
          message: 'You are browsing as a guest.\nLog in to see your profile, votes, posts and saved posts.',
        ),
      );
    }
    final user = profile ?? const AppUser();
    final showError = !_loading && _error != null && user.userId.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(user.displayName),
        actions: [
          if (_isSelf)
            IconButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
              ),
              tooltip: 'Profile settings',
              icon: const Icon(Icons.settings_outlined),
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            const Tab(text: 'Posts'),
            const Tab(text: 'Upvotes'),
            const Tab(text: 'Comments'),
            if (_isSelf) const Tab(text: 'Saved'),
          ],
        ),
      ),
      body: Column(
        children: [
          ProfileHeader(user: user),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: showError
                ? ErrorState(message: _error!, onRetry: _load)
                : !_loading && user.userId.isEmpty
                ? const EmptyState(
                    icon: Icons.person_off_outlined,
                    message: 'Could not load this profile.',
                  )
                : TabBarView(
                    controller: _tabs,
                    children: [
                      ProfileFeed(
                        key: PageStorageKey('profile-posts-${user.userId}'),
                        userId: user.userId,
                        type: 'upload',
                      ),
                      ProfileFeed(
                        key: PageStorageKey('profile-upvotes-${user.userId}'),
                        userId: user.userId,
                        type: 'upvote',
                      ),
                      ProfileCommentsFeed(
                        key: PageStorageKey('profile-comments-${user.userId}'),
                        user: user,
                        active: _tabIndex == 2,
                      ),
                      if (_isSelf)
                        ProfileFeed(
                          key: PageStorageKey('profile-saved-${user.userId}'),
                          userId: user.userId,
                          type: 'saved',
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
