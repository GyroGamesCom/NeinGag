import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

/// A request to tint one comment's row for a moment.
///
/// Each instance plays once, so a row that is scrolled away and built again
/// does not flash a second time.
class CommentHighlight {
  /// Marks a comment the reader was taken to, such as the one a notification
  /// points at.
  CommentHighlight.reveal(this.comment)
    : opacity = 0.34,
      duration = const Duration(milliseconds: 2400);

  /// Shows where the list landed after a long branch was folded.
  CommentHighlight.landing(this.comment)
    : opacity = 0.26,
      duration = const Duration(milliseconds: 900);

  final Comment comment;
  final double opacity;
  final Duration duration;

  bool _played = false;
}

/// Identifies a comment's row in the list, whether it is open or folded.
///
/// Keyed by the comment object rather than its id: a malformed response with
/// repeated ids must not end in a duplicate-key crash.
class CommentRowKey extends GlobalObjectKey {
  const CommentRowKey(Comment super.value);
}

/// Tints [child] while [highlight] plays and leaves it alone otherwise.
class HighlightFlash extends StatefulWidget {
  const HighlightFlash({super.key, this.highlight, required this.child});

  final CommentHighlight? highlight;
  final Widget child;

  @override
  State<HighlightFlash> createState() => _HighlightFlashState();
}

class _HighlightFlashState extends State<HighlightFlash>
    with SingleTickerProviderStateMixin {
  /// The tint stays put first, so the eye can find the row, and then fades.
  static const _fade = Interval(0.5, 1, curve: Curves.easeOut);

  /// Created on the first highlight only; most rows never get one.
  AnimationController? _controller;
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void didUpdateWidget(HighlightFlash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _play();
  }

  void _play() {
    final highlight = widget.highlight;
    if (highlight == null || highlight._played) return;
    highlight._played = true;
    _opacity = highlight.opacity;
    // Reduced motion must not cut the hint short: a colour fade does not move
    // anything.
    final controller = _controller ??= AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve,
    );
    controller
      ..duration = highlight.duration
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primaryContainer;
    final progress = _controller ?? kAlwaysCompleteAnimation;
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final opacity = _opacity * (1 - _fade.transform(progress.value));
        return DecoratedBox(
          decoration: BoxDecoration(
            color: opacity == 0 ? null : color.withValues(alpha: opacity),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
