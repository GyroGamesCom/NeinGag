import 'package:flutter/material.dart';

/// Floating buttons for a thread whose top-level comment is out of view, so
/// the reader can close it or move on without scrolling back.
class ThreadControls extends StatelessWidget {
  const ThreadControls({
    super.key,
    required this.visible,
    required this.onCollapse,
    required this.onNext,
    required this.onPrevious,
  });

  final bool visible;
  final VoidCallback onCollapse;

  /// Null when there is no further top-level comment.
  final VoidCallback? onNext;
  final VoidCallback onPrevious;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.85, end: 1).animate(animation),
          alignment: Alignment.bottomRight,
          child: child,
        ),
      ),
      child: visible ? _panel(context) : const SizedBox.shrink(),
    );
  }

  Widget _panel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      elevation: 3,
      clipBehavior: Clip.antiAlias,
      shape: StadiumBorder(side: BorderSide(color: scheme.outlineVariant)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ControlButton(
            icon: Icons.unfold_less,
            tooltip: 'Collapse thread',
            onTap: onCollapse,
          ),
          SizedBox(
            height: 22,
            child: VerticalDivider(width: 1, color: scheme.outline),
          ),
          _ControlButton(
            icon: Icons.arrow_downward_rounded,
            tooltip: 'Next comment',
            onTap: onNext,
            onLongPress: onPrevious,
            longPressHint: 'go to the previous comment',
          ),
        ],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.onLongPress,
    this.longPressHint,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? longPressHint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      // A long press on this button already means something else.
      triggerMode: onLongPress == null ? null : TooltipTriggerMode.manual,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        onLongPressHint: longPressHint,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            width: 50,
            height: 46,
            child: Icon(
              icon,
              size: 22,
              color: onTap == null ? scheme.outlineVariant : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
