import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';
import '../state/app_state.dart';
import '../state/feed_controller.dart';
import 'bottom_bar.dart';
import 'create_post_page.dart';
import 'feed_page.dart';
import 'media_player.dart';
import 'notifications_page.dart';
import 'profile/profile_page.dart';
import 'search_page.dart';
import 'shell/app_drawer.dart';
import 'shell/root_top_bar.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _navSlideDuration = Duration(milliseconds: 280);

  int _index = 0;
  FeedController? _home, _top, _trending, _fresh;
  bool _navHidden = false;
  double _scrollAccum = 0;
  double _revealAccum = 0;
  DateTime? _lastTabTap;
  int? _lastTabIndex;

  /// Drives the top bar and the tab bar with a single value so both slide
  /// away together and come back together.
  late final AnimationController _navAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _navAnim = AnimationController(
      vsync: this,
      duration: _navSlideDuration,
      value: 1,
    );
    final app = context.read<AppState>();
    // v2 keys invalidate caches saved by older builds, whose cursors were
    // `feed-list` tokens and cannot be used with `post-list`.
    _home = _make(app, 'feed:hot:v2', 'hot');
    _top = _make(app, 'feed:top:v2', 'top');
    _trending = _make(app, 'feed:trending:v2', 'trending');
    _fresh = _make(app, 'feed:fresh:v2', 'fresh');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _navAnim.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    unawaited(context.read<AppState>().refreshNotificationUnreadCount());
  }

  FeedController _make(AppState app, String key, String type) {
    return FeedController(
      app: app,
      key: key,
      fetcher: ({String? cursor, required int count}) =>
          app.api.postList(type: type, olderThan: cursor, count: count),
    );
  }

  void _open(Widget page) {
    FeedVideoPlayback.pauseAll();
    _showNav();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Future<void> _openCreatePost() async {
    FeedVideoPlayback.pauseAll();
    _showNav();
    final published = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const CreatePostPage()));
    if (published != true || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Post published')));
    // New posts start in Fresh, so pull it in while the success screen closes.
    unawaited(_fresh?.refresh());
  }

  void _showNav() {
    _scrollAccum = 0;
    _revealAccum = 0;
    if (_navHidden) setState(() => _navHidden = false);
    if (_navAnim.value < 1) _navAnim.forward();
  }

  void _hideNav() {
    _scrollAccum = 0;
    _revealAccum = 0;
    if (!_navHidden) setState(() => _navHidden = true);
    _navAnim.reverse();
  }

  void _selectTab(int i) {
    _showNav();
    if (i != _index) {
      FeedVideoPlayback.pauseAll();
      setState(() => _index = i);
    }
  }

  /// A tap selects the tab; a second tap on the same tab within
  /// [_doubleTapWindow] asks before refreshing that feed and jumping back to
  /// its very top.
  void _onTabTap(int i) {
    final now = DateTime.now();
    final last = _lastTabTap;
    final isDoubleTap =
        _lastTabIndex == i &&
        last != null &&
        now.difference(last) < _doubleTapWindow;
    _lastTabTap = now;
    _lastTabIndex = i;
    if (isDoubleTap) {
      _lastTabTap = null;
      _lastTabIndex = null;
      HapticFeedback.mediumImpact();
      unawaited(_confirmRefresh(i));
      return;
    }
    _selectTab(i);
  }

  static const _doubleTapWindow = Duration(milliseconds: 400);

  /// How far the feed has to travel back upwards (as a fraction of the
  /// viewport) before the bars re-appear.
  static const _revealFraction = 0.30;

  /// Height of the floating top bar, including the status bar inset. The feed
  /// keeps its first post below this area when it is at the very top.
  double _topClearance(BuildContext context) =>
      (AppBarTheme.of(context).toolbarHeight ?? kToolbarHeight) +
      MediaQuery.paddingOf(context).top;

  FeedController _feedAt(int i) => [_home!, _top!, _trending!, _fresh!][i];

  Future<void> _confirmRefresh(int i) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Do you want to refresh feed?',
                textAlign: TextAlign.center,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('No'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('Yes'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true) return;
    _showNav();
    FeedVideoPlayback.pauseAll();
    await _feedAt(i).refresh(jumpToTop: true);
  }

  /// Slides the top bar and tab bar away while the feed is dragged downwards.
  /// They come back once the feed itself has scrolled back up by
  /// [_revealFraction] of the viewport — momentum scrolling after the finger is
  /// released counts too — or when the feed reaches its very top. Only the root
  /// feed lists (depth 0) count, so nested scrollables never move the bars.
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (!context.read<AppState>().settings.autoHideTabBar) return false;

    if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      _scrollAccum = 0;
      return false;
    }
    if (notification is! ScrollUpdateNotification) return false;

    final delta = notification.scrollDelta ?? 0;
    if (delta == 0) return false;

    if (_navHidden) {
      final topClearance = _topClearance(context);
      // Reaching the top of the feed always brings the bars straight back.
      // Start a little early (while scrolling up) so the floating top bar is
      // already covering the feed's top clearance before it can be exposed as
      // an empty strip.
      if (notification.metrics.pixels <= 0 ||
          (delta < 0 && notification.metrics.pixels <= topClearance * 2)) {
        _showNav();
        return false;
      }
      // Accumulate the feed's real movement, including fling momentum, so a
      // short flick that keeps scrolling counts by distance travelled.
      _revealAccum = (_revealAccum - delta).clamp(0.0, double.infinity);
      if (_revealAccum >=
          notification.metrics.viewportDimension * _revealFraction) {
        _showNav();
      }
      return false;
    }

    // Only a finger drag tucks the bar away; programmatic scroll jumps do not.
    if (notification.dragDetails == null) return false;
    if (delta <= 0) {
      _scrollAccum = 0;
      return false;
    }
    _scrollAccum += delta;
    // The floating app bar keeps a matching top clearance at the start of the
    // feed. Wait until that clearance has scrolled away so hiding the bar never
    // exposes an empty strip above the first post; after that a short drag is
    // enough.
    final topClearance = _topClearance(context);
    if (_scrollAccum > 16 && notification.metrics.pixels >= topClearance) {
      _hideNav();
    }
    return false;
  }

  Future<void> _toggleAutoplay() async {
    final app = context.read<AppState>();
    final next = !app.settings.autoplayVideos;
    await app.setAutoplayVideos(next);
    if (!next) FeedVideoPlayback.pauseAll();
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(next ? 'Feed autoplay on' : 'Feed autoplay off'),
            duration: const Duration(seconds: 1),
          ),
        );
    }
  }

  Future<void> _toggleVideoSound() async {
    final app = context.read<AppState>();
    final next = !app.settings.videoSound;
    await app.setVideoSound(next);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(next ? 'Video sound on' : 'Video sound off'),
            duration: const Duration(seconds: 1),
          ),
        );
    }
  }

  Future<void> _toggleImagesOnly() async {
    final app = context.read<AppState>();
    final next = !app.settings.imagesOnlyFeed;
    if (next) FeedVideoPlayback.pauseAll();
    await app.setImagesOnlyFeed(next);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              next ? 'Feed: images & GIFs only' : 'Feed: everything',
            ),
            duration: const Duration(seconds: 1),
          ),
        );
    }
  }

  Future<void> _toggleDimScreen() async {
    final app = context.read<AppState>();
    final darkThemeActive = Theme.of(context).brightness == Brightness.dark;
    final active = app.settings.dimScreenActive(darkThemeActive);
    // Turning it back on from the bar follows the dark theme again so it does
    // not stay dim after the app switches to the light theme.
    await app.setDimScreenMode(
      active ? DimScreenMode.off : DimScreenMode.automatic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final topClearance = _topClearance(context);
    if (!app.settings.autoHideTabBar && _navHidden) {
      // Turning the feature off while the bars are tucked away brings them
      // back and clears the hidden state for when it is turned on again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showNav();
      });
    }
    final scaffold = Scaffold(
      onDrawerChanged: (isOpened) {
        if (isOpened) {
          FeedVideoPlayback.pauseAll();
          _showNav();
        }
      },
      extendBody: true,
      drawer: AppDrawer(onOpen: _open, onCreatePost: _openCreatePost),
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        // The app bar is translated off-screen while scrolling, so keep the
        // status bar icons readable even when it no longer covers the inset.
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScrollNotification,
                child: IndexedStack(
                  index: _index,
                  children: [
                    FeedPage(
                      controller: _home!,
                      title: 'Home',
                      topClearance: topClearance,
                    ),
                    FeedPage(
                      controller: _top!,
                      title: 'Top',
                      topClearance: topClearance,
                    ),
                    FeedPage(
                      controller: _trending!,
                      title: 'Trending',
                      topClearance: topClearance,
                    ),
                    FeedPage(
                      controller: _fresh!,
                      title: 'Fresh',
                      topClearance: topClearance,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: RootTopBar(
                animation: _navAnim,
                hidden: _navHidden,
                fullHeight: topClearance,
                app: app,
                onToggleDimScreen: _toggleDimScreen,
                onToggleAutoplay: _toggleAutoplay,
                onToggleVideoSound: _toggleVideoSound,
                onToggleImagesOnly: _toggleImagesOnly,
                onSearch: () => _open(const SearchPage()),
                onNotifications: () => _open(const NotificationsPage()),
                onProfile: () => _open(const ProfilePage()),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AnimatedBuilder(
        animation: _navAnim,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(_navAnim.value);
          return IgnorePointer(
            ignoring: _navHidden && app.settings.autoHideTabBar,
            child: FractionalTranslation(
              translation: Offset(0, 1.3 * (1 - t)),
              child: child,
            ),
          );
        },
        child: FloatingTabBar(
          index: _index,
          onSelected: _onTabTap,
          items: const [
            BottomTabItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home,
              label: 'Home',
            ),
            BottomTabItem(
              icon: Icons.local_fire_department_outlined,
              selectedIcon: Icons.local_fire_department,
              label: 'Top',
            ),
            BottomTabItem(
              icon: Icons.trending_up,
              selectedIcon: Icons.trending_up,
              label: 'Trending',
            ),
            BottomTabItem(
              icon: Icons.bolt_outlined,
              selectedIcon: Icons.bolt,
              label: 'Fresh',
            ),
          ],
        ),
      ),
    );

    // When another screen is pushed on top (post viewer, search, settings...),
    // let the feed sink slightly and dim instead of remaining a flat backdrop.
    // Only a translation is used, never a scale: Hero measures destination
    // rectangles through this transform, and keeping the size unchanged avoids
    // a size snap when a shared photo lands back on its card.
    final secondary = ModalRoute.of(context)?.secondaryAnimation;
    if (secondary == null) return scaffold;
    return ColoredBox(
      color: Colors.black,
      child: AnimatedBuilder(
        animation: secondary,
        child: scaffold,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(
            secondary.value.clamp(0.0, 1.0),
          );
          if (t == 0) return child!;
          return Stack(
            fit: StackFit.expand,
            children: [
              Transform.translate(offset: Offset(0, 18 * t), child: child),
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.32 * t),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
