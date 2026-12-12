import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/action_layout.dart';
import '../../core/settings.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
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
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: SizedBox(
        height: 64,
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
              LayoutId(id: spec.id, child: _actionFor(spec.id, theme)),
          ],
        ),
      ),
    );
  }

  Widget _actionFor(String id, ThemeData theme) {
    final up = post.voteState == 1;
    final down = post.voteState == -1;
    switch (id) {
      case 'up':
        return _action(
          icon: up ? Icons.arrow_upward : Icons.arrow_upward_outlined,
          label: CountText.short(post.upVotes),
          color: up ? theme.colorScheme.primary : null,
          onTap: () => onVote(1),
        );
      case 'down':
        return _action(
          icon: down ? Icons.arrow_downward : Icons.arrow_downward_outlined,
          label: CountText.short(post.downVotes),
          color: down ? Colors.blue : null,
          onTap: () => onVote(-1),
        );
      case 'comments':
        return _action(
          icon: Icons.mode_comment_outlined,
          label: CountText.short(post.commentsCount),
          onTap: onOpenComments,
        );
      case 'save':
        return IconButton(
          onPressed: onToggleSave,
          visualDensity: VisualDensity.compact,
          icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
          tooltip: saved ? 'Remove saved' : 'Save',
        );
      case 'browser':
        return IconButton(
          onPressed: () => launchUrl(
            Uri.parse(post.link),
            mode: LaunchMode.externalApplication,
          ),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.open_in_new),
          tooltip: 'Open in browser',
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _action({
    required IconData icon,
    required String label,
    Color? color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, color: color)),
          ],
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
