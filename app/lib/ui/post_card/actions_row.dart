import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/action_layout.dart';
import '../../core/settings.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../vote_button.dart';
import '../widgets.dart';

/// The settings-driven row of vote, comment, save and browser actions shown at
/// the bottom of a post card.
class PostActionRow extends StatelessWidget {
  const PostActionRow({
    super.key,
    required this.post,
    required this.saved,
    required this.version,
    required this.onVote,
    required this.onOpenComments,
    required this.onToggleSave,
  });

  static const _height = 56.0;

  final Post post;
  final bool saved;

  /// Changes whenever the saved action positions change; used as the key so
  /// the row is rebuilt from scratch.
  final int version;
  final ValueChanged<int> onVote;
  final VoidCallback onOpenComments;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final settings = context.read<AppState>().settings;
    final visible = [
      for (final spec in postActionSpecs)
        if (settings.isActionVisible(spec.id)) spec,
    ];
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey(version),
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
      child: SizedBox(
        height: _height,
        width: double.infinity,
        child: CustomMultiChildLayout(
          delegate: PostActionRowLayout(
            ids: [for (final spec in visible) spec.id],
            xs: {
              for (final spec in visible) spec.id: settings.actionXFor(spec.id),
            },
          ),
          children: [
            for (final spec in visible)
              LayoutId(
                id: spec.id,
                child: _tapTarget(
                  onTap: () => _runAction(spec.id),
                  child: _actionFor(spec.id, theme),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Makes the full height of the row respond around the slim [child], so a
  /// thumb landing just above or below a button still hits it. A tap on the
  /// button itself is handled by the button alone.
  Widget _tapTarget({required VoidCallback onTap, required Widget child}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: SizedBox(
        height: _height,
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }

  void _runAction(String id) {
    switch (id) {
      case 'up':
        HapticFeedback.lightImpact();
        onVote(1);
      case 'down':
        HapticFeedback.lightImpact();
        onVote(-1);
      case 'comments':
        onOpenComments();
      case 'save':
        onToggleSave();
      case 'browser':
        launchUrl(Uri.parse(post.link), mode: LaunchMode.externalApplication);
    }
  }

  Widget _actionFor(String id, ThemeData theme) {
    final scheme = theme.colorScheme;
    switch (id) {
      case 'up':
        return VoteButton(
          kind: VoteKind.up,
          active: post.voteState == 1,
          label: CountText.short(post.upVotes),
          onTap: () => onVote(1),
        );
      case 'down':
        return VoteButton(
          kind: VoteKind.down,
          active: post.voteState == -1,
          label: CountText.short(post.downVotes),
          onTap: () => onVote(-1),
        );
      case 'comments':
        return _pill(
          scheme: scheme,
          icon: Icons.chat_bubble_outline_rounded,
          label: CountText.short(post.commentsCount),
          onTap: onOpenComments,
        );
      case 'save':
        return IconButton(
          onPressed: onToggleSave,
          visualDensity: VisualDensity.compact,
          color: saved ? scheme.primary : scheme.onSurfaceVariant,
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Icon(
              saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              key: ValueKey(saved),
            ),
          ),
          tooltip: saved ? 'Remove saved' : 'Save',
        );
      case 'browser':
        return IconButton(
          onPressed: () => _runAction(id),
          visualDensity: VisualDensity.compact,
          color: scheme.onSurfaceVariant,
          icon: const Icon(Icons.ios_share_rounded),
          tooltip: 'Open in browser',
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _pill({
    required ColorScheme scheme,
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return Material(
      color: scheme.surfaceContainer,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Places action buttons at their saved horizontal positions and keeps them
/// from overlapping, even when the rendered chips are wider than in the
/// settings preview.
class PostActionRowLayout extends MultiChildLayoutDelegate {
  PostActionRowLayout({required this.ids, required this.xs});

  final List<String> ids;
  final Map<String, double> xs;

  @override
  void performLayout(Size size) {
    final sizes = <String, Size>{};
    for (final id in ids) {
      sizes[id] = layoutChild(id, BoxConstraints.loose(size));
    }

    final widths = <String, double>{for (final id in ids) id: sizes[id]!.width};
    final desired = <String, double>{
      for (final id in ids) id: (xs[id] ?? 0) * (size.width - widths[id]!),
    };
    final lefts = resolvePostActionLefts(
      widths: widths,
      desiredLefts: desired,
      totalWidth: size.width,
    );

    for (final id in ids) {
      final height = sizes[id]!.height;
      var top = (size.height - height) / 2;
      if (top < 0) top = 0;
      positionChild(id, Offset(lefts[id] ?? 0, top));
    }
  }

  @override
  bool shouldRelayout(PostActionRowLayout oldDelegate) {
    if (oldDelegate.ids.length != ids.length) return true;
    for (var i = 0; i < ids.length; i++) {
      if (oldDelegate.ids[i] != ids[i]) return true;
      if (oldDelegate.xs[ids[i]] != xs[ids[i]]) return true;
    }
    return false;
  }
}
