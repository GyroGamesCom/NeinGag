import 'dart:ui';

import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../widgets.dart';
import 'drawer_widgets.dart';

/// The root app bar. It floats above the feed and only slides up when the
/// tab bar hides; the feed never re-lays out, so scrolling does not make the
/// content jump. The cat logo doubles as the menu button and opens the drawer
/// of the enclosing [Scaffold].
class RootTopBar extends StatelessWidget {
  const RootTopBar({
    super.key,
    required this.animation,
    required this.hidden,
    required this.fullHeight,
    required this.app,
    required this.onToggleDimScreen,
    required this.onToggleAutoplay,
    required this.onToggleVideoSound,
    required this.onToggleImagesOnly,
    required this.onSearch,
    required this.onNotifications,
    required this.onProfile,
  });

  /// Drives the slide between fully visible ([animation] value 1) and tucked
  /// away (value 0).
  final Animation<double> animation;

  /// Whether the bar has been hidden by scrolling.
  final bool hidden;

  /// Height of the bar including the status bar inset.
  final double fullHeight;

  final AppState app;
  final VoidCallback onToggleDimScreen;
  final VoidCallback onToggleAutoplay;
  final VoidCallback onToggleVideoSound;
  final VoidCallback onToggleImagesOnly;
  final VoidCallback onSearch;
  final VoidCallback onNotifications;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(animation.value);
        return IgnorePointer(
          ignoring: hidden,
          child: Transform.translate(
            offset: Offset(0, -fullHeight * (1 - t)),
            child: child,
          ),
        );
      },
      child: SizedBox(
        height: fullHeight,
        width: double.infinity,
        child: Builder(
          builder: (context) {
            final darkThemeActive =
                Theme.of(context).brightness == Brightness.dark;
            final dimActive = app.settings.dimScreenActive(darkThemeActive);
            final scheme = Theme.of(context).colorScheme;
            return ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: AppBar(
                  automaticallyImplyLeading: false,
                  backgroundColor: Theme.of(context).scaffoldBackgroundColor
                      .withValues(alpha: 0.82),
                  titleSpacing: 8,
                  shape: Border(
                    bottom: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.6),
                      width: 0.5,
                    ),
                  ),
                  // The logo is the menu button: tapping it opens the drawer.
                  title: const CatMenuButton(size: 30),
                  actions: [
                    if (darkThemeActive || dimActive)
                      IconButton(
                        tooltip: dimActive
                            ? 'Turn dim screen off'
                            : 'Dim screen',
                        icon: Icon(
                          dimActive ? Icons.bedtime : Icons.bedtime_outlined,
                        ),
                        onPressed: onToggleDimScreen,
                      ),
                    IconButton(
                      tooltip: app.settings.autoplayVideos
                          ? 'Turn autoplay off'
                          : 'Turn autoplay on',
                      icon: Icon(
                        app.settings.autoplayVideos
                            ? Icons.play_circle_fill
                            : Icons.play_circle_outline,
                      ),
                      onPressed: onToggleAutoplay,
                    ),
                    ListenableBuilder(
                      listenable: app.settings,
                      builder: (context, _) {
                        final imagesOnly = app.settings.imagesOnlyFeed;
                        final soundOn = !imagesOnly && app.settings.videoSound;
                        return IconButton(
                          tooltip: imagesOnly
                              ? 'Sound is off while showing images & GIFs only'
                              : soundOn
                              ? 'Turn video sound off'
                              : 'Turn video sound on',
                          icon: Icon(
                            soundOn ? Icons.volume_up : Icons.volume_off,
                          ),
                          onPressed: imagesOnly ? null : onToggleVideoSound,
                        );
                      },
                    ),
                    ListenableBuilder(
                      listenable: app.settings,
                      builder: (context, _) {
                        final imagesOnly = app.settings.imagesOnlyFeed;
                        return IconButton(
                          tooltip: imagesOnly
                              ? 'Showing images & GIFs only — tap for everything'
                              : 'Show only images & GIFs (no sound)',
                          icon: Icon(
                            imagesOnly ? Icons.image : Icons.image_outlined,
                          ),
                          color: imagesOnly ? scheme.primary : null,
                          onPressed: onToggleImagesOnly,
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Search',
                      icon: const Icon(Icons.search),
                      onPressed: onSearch,
                    ),
                    IconButton(
                      tooltip: app.notificationUnreadCount > 0
                          ? 'Notifications (${app.notificationUnreadCount} unread)'
                          : 'Notifications',
                      icon: Badge(
                        isLabelVisible: app.notificationUnreadCount > 0,
                        label: Text(
                          app.notificationUnreadCount > 99
                              ? '99+'
                              : '${app.notificationUnreadCount}',
                        ),
                        child: const Icon(Icons.notifications_none),
                      ),
                      onPressed: onNotifications,
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: onProfile,
                        child: AppAvatar(user: app.user, radius: 16),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
