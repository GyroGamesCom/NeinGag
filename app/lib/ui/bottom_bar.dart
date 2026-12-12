import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One destination in the floating tab bar.
class BottomTabItem {
  const BottomTabItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// iOS-style floating tab bar: a translucent pill that blurs the feed
/// scrolling underneath it. It follows the theme — frosted white in light
/// mode, frosted graphite in dark mode. Tapping a destination fires a
/// selection haptic.
class FloatingTabBar extends StatelessWidget {
  const FloatingTabBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
  });

  final List<BottomTabItem> items;
  final int index;
  final ValueChanged<int> onSelected;

  static const double _radius = 30;
  static const double _height = 64;
  static const double _topGap = 8;

  /// Distance from the bottom of the screen to the top of the pill, so pages
  /// can keep their content and floating buttons clear of the bar.
  static double overlayHeight(BuildContext context) {
    return _bottomGap(context) + _height + _topGap;
  }

  /// iOS home-indicator insets are large, so floating bars sit *inside* them
  /// rather than on top of the inset. Android system navigation is a real
  /// window region, so the bar stays above it.
  static double _bottomGap(BuildContext context) {
    if (Theme.of(context).platform == TargetPlatform.iOS) return 16;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return math.max(inset, 8) + 4;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glass = dark ? const Color(0xD91C1C21) : const Color(0xE6FFFFFF);
    final edge = dark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.06);
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, _topGap, 16, _bottomGap(context)),
        child: SizedBox(
          height: _height,
          child: Stack(
            children: [
              // Soft drop shadow so the pill lifts off the feed.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_radius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.45 : 0.10,
                        ),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                ),
              ),
              // Frosted glass.
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_radius),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: 28,
                      sigmaY: 28,
                      tileMode: TileMode.decal,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: glass,
                        borderRadius: BorderRadius.circular(_radius),
                      ),
                    ),
                  ),
                ),
              ),
              // Hairline highlight on the glass edge.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_radius),
                      border: Border.all(color: edge),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _TabButton(
                        item: items[i],
                        selected: i == index,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelected(i);
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final BottomTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final scheme = Theme.of(context).colorScheme;
    final color = selected
        ? scheme.primary
        : scheme.onSurface.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      selected: selected,
      label: widget.item.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selected ? widget.item.selectedIcon : widget.item.icon,
                    size: 22,
                    color: color,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.1,
                      letterSpacing: 0.1,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
