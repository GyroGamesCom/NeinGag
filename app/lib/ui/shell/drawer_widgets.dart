import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/app_info.dart';
import '../cat_logo.dart';

/// Cat logo used as the drawer button, matching the root top bar. Use it for
/// the leading slot of an app bar whose scaffold has a drawer, instead of the
/// default hamburger icon.
class CatMenuButton extends StatelessWidget {
  const CatMenuButton({super.key, this.size = 24});

  /// Height of the cat logo; the width follows the cat's proportions.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Menu',
      child: Semantics(
        button: true,
        label: 'Open menu',
        child: InkResponse(
          onTap: () => Scaffold.of(context).openDrawer(),
          radius: size,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: CatLogo(size: size),
          ),
        ),
      ),
    );
  }
}

/// Brand row shared by the side menu and the Interests panel.
class DrawerBrand extends StatelessWidget {
  const DrawerBrand({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 18),
      child: Row(
        children: [
          const CatLogo(size: 28),
          const SizedBox(width: 10),
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Uppercase group label shared by the side menu and the Interests panel.
class DrawerSectionLabel extends StatelessWidget {
  const DrawerSectionLabel(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(12, 0, 12, 6),
  });

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Navigation row shared by the side menu and the Interests panel: a rounded
/// icon badge, a label and optional trailing controls.
class DrawerNavItem extends StatelessWidget {
  const DrawerNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.subtitle,
    this.trailing,
    this.selected = false,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? subtitle;
  final Widget? trailing;
  final bool selected;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = muted ? scheme.onSurfaceVariant : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? scheme.surface : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary.withValues(alpha: 0.14)
                        : scheme.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: selected
                          ? scheme.primary.withValues(alpha: 0.35)
                          : scheme.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 19,
                    color: selected ? scheme.primary : fg,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Muted app version line under the menu's bottom actions.
///
/// Stays empty until the platform reports the package info, and in hosts where
/// the lookup is unavailable (tests, desktop without the plugin).
class DrawerVersionLabel extends StatelessWidget {
  const DrawerVersionLabel({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Center(
        child: FutureBuilder<PackageInfo>(
          future: appPackageInfo(),
          builder: (context, snapshot) {
            final info = snapshot.data;
            if (info == null) return const SizedBox.shrink();
            return Text(
              formatAppVersion(info),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            );
          },
        ),
      ),
    );
  }
}
