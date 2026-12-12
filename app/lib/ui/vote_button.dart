import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme/app_theme.dart';

enum VoteKind { up, down }

/// A pill-shaped vote control. When [active] the pill fills with the vote
/// colour, the icon turns solid and the button gives a short bounce, so a vote
/// is obvious at a glance in the feed and in comments.
class VoteButton extends StatefulWidget {
  const VoteButton({
    super.key,
    required this.kind,
    required this.active,
    required this.label,
    required this.onTap,
    this.compact = false,
    this.thumbs = false,
  });

  final VoteKind kind;
  final bool active;
  final String label;
  final VoidCallback onTap;

  /// Smaller variant used in comment rows.
  final bool compact;

  /// Use thumbs instead of arrows (comments).
  final bool thumbs;

  @override
  State<VoteButton> createState() => _VoteButtonState();
}

class _VoteButtonState extends State<VoteButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.32,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.32,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.elasticOut)),
      weight: 60,
    ),
  ]).animate(_bounce);

  @override
  void didUpdateWidget(VoteButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _bounce.forward(from: 0);
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  IconData get _icon {
    final up = widget.kind == VoteKind.up;
    if (widget.thumbs) {
      if (up) {
        return widget.active ? Icons.thumb_up_alt : Icons.thumb_up_alt_outlined;
      }
      return widget.active
          ? Icons.thumb_down_alt
          : Icons.thumb_down_alt_outlined;
    }
    return up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.kind == VoteKind.up
        ? AppColors.upvote
        : AppColors.downvote(context);
    final active = widget.active;
    final fg = active ? accent : scheme.onSurfaceVariant;
    final bg = active
        ? accent.withValues(alpha: 0.14)
        : (widget.compact ? Colors.transparent : scheme.surfaceContainer);
    final iconSize = widget.compact ? 15.0 : 19.0;
    final hasLabel = widget.label.isNotEmpty;

    return Semantics(
      button: true,
      toggled: active,
      label: widget.kind == VoteKind.up ? 'Upvote' : 'Downvote',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onTap();
          },
          customBorder: const StadiumBorder(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? 8 : 12,
              vertical: widget.compact ? 5 : 8,
            ),
            decoration: ShapeDecoration(
              color: bg,
              shape: StadiumBorder(
                side: BorderSide(
                  color: active
                      ? accent.withValues(alpha: 0.35)
                      : Colors.transparent,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: _scale,
                  child: Icon(
                    _icon,
                    size: iconSize,
                    color: fg,
                    weight: active ? 700 : 400,
                  ),
                ),
                if (hasLabel) ...[
                  SizedBox(width: widget.compact ? 4 : 6),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontSize: widget.compact ? 11.5 : 13,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: fg,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    child: Text(widget.label),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
