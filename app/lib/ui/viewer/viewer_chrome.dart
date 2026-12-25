import 'dart:ui';

import 'package:flutter/material.dart';

import '../../models/models.dart';

/// The post title over the top of the media.
///
/// It is purely informative, so touches go through it: swipes, pinches and taps
/// that start on the title still reach the media.
class ViewerTitleBar extends StatelessWidget {
  const ViewerTitleBar({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black54, Colors.transparent],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white38,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Leaves room for the viewer's back button.
                  const SizedBox(width: 52),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: 2,
                        right: 12,
                        bottom: 10,
                      ),
                      child: Text(
                        title.isEmpty ? 'Post' : title,
                        softWrap: true,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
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

/// The controls of a full-screen video, laid over the bottom of its picture.
///
/// They come and go with the rest of the chrome. While they are hidden, touches
/// go through to the picture.
class ViewerVideoControls extends StatelessWidget {
  const ViewerVideoControls({
    super.key,
    required this.visible,
    this.fullScreen = 1,
    required this.child,
  });

  final bool visible;

  /// 1 in full screen, 0 where the controls sit below the picture and need
  /// neither a shade nor room for the system's home indicator.
  final double fullScreen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                Colors.black.withValues(alpha: 0.6 * fullScreen),
                Colors.transparent,
              ],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: safeBottom * fullScreen),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// How far a comments panel whose top edge is at [panelTop] has moved under the
/// back button in the screen's corner, from 0 (clear of it) to 1.
double viewerHeaderCollapse({
  required double panelTop,
  required double safeTop,
}) => (1 - panelTop / (safeTop + 72)).clamp(0.0, 1.0);

/// The bar on top of the comments: how many there are and what the post is
/// tagged with.
///
/// It moves with the panel. Arriving at the top of the screen it gradually
/// makes room for the status bar and the back button, so it never jumps between
/// two layouts.
class ViewerCommentsHeader extends StatelessWidget {
  const ViewerCommentsHeader({
    super.key,
    required this.post,
    required this.panelTop,
    required this.safeTop,
  });

  final Post post;

  /// Distance between the panel and the top of the screen.
  final double panelTop;

  /// Height of the status bar or notch.
  final double safeTop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final collapse = viewerHeaderCollapse(panelTop: panelTop, safeTop: safeTop);
    return Container(
      constraints: BoxConstraints(minHeight: lerpDouble(38, 56, collapse)!),
      margin: EdgeInsets.only(top: (safeTop - panelTop).clamp(0.0, safeTop)),
      padding: EdgeInsets.fromLTRB(lerpDouble(16, 56, collapse)!, 10, 16, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.mode_comment_outlined, size: 18),
          const SizedBox(width: 8),
          Text(
            'Comments',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${post.commentsCount}',
            style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
          ),
          const Spacer(),
          if (post.tags.isNotEmpty)
            Flexible(
              child: Text(
                post.tags.take(3).map((t) => '#$t').join(' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
