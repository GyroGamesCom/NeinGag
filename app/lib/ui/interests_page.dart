import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'tag_feed_page.dart';

const _interests = [
  'funny',
  'wtf',
  'gif',
  'video',
  'memes',
  'gaming',
  'movies',
  'anime',
  'food',
  'sports',
  'science',
  'politics',
  'relationship',
  'aww',
  'wholesome',
  'dank',
  'cat',
  'dog',
  'nostalgia',
  'askgag',
];

const _interestIcons = <String, IconData>{
  'funny': Icons.sentiment_very_satisfied,
  'wtf': Icons.help_outline,
  'gif': Icons.gif_box_outlined,
  'video': Icons.videocam_outlined,
  'memes': Icons.emoji_emotions_outlined,
  'gaming': Icons.sports_esports_outlined,
  'movies': Icons.movie_outlined,
  'anime': Icons.animation,
  'food': Icons.restaurant_outlined,
  'sports': Icons.sports_soccer,
  'science': Icons.science_outlined,
  'politics': Icons.account_balance_outlined,
  'relationship': Icons.favorite_border,
  'aww': Icons.pets,
  'wholesome': Icons.volunteer_activism_outlined,
  'dank': Icons.local_fire_department_outlined,
  'cat': Icons.pets,
  'dog': Icons.pets,
  'nostalgia': Icons.history,
  'askgag': Icons.question_answer_outlined,
};

class InterestsPage extends StatefulWidget {
  const InterestsPage({super.key});

  @override
  State<InterestsPage> createState() => _InterestsPageState();
}

class _InterestsPageState extends State<InterestsPage> {
  String _selected = 'funny';

  void _goHome() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _select(String tag, {required bool closeDrawer}) {
    setState(() => _selected = tag);
    if (closeDrawer) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        final menu = _InterestsMenu(
          selected: _selected,
          pinned: app.settings.pinnedInterests,
          onHome: _goHome,
          onSelect: (tag) => _select(tag, closeDrawer: !wide),
          onPin: app.togglePinnedInterest,
        );
        return Scaffold(
          appBar: AppBar(title: Text(wide ? 'Interests' : '#$_selected')),
          drawer: wide ? null : Drawer(child: menu),
          body: wide
              ? Row(
                  children: [
                    SizedBox(width: 250, child: menu),
                    const VerticalDivider(width: 1),
                    Expanded(child: _content(app)),
                  ],
                )
              : _content(app),
        );
      },
    );
  }

  Widget _content(AppState app) {
    final pinned = app.settings.pinnedInterests;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
          child: Row(
            children: [
              Icon(_interestIcons[_selected] ?? Icons.tag, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '#$_selected',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                onPressed: () => app.togglePinnedInterest(_selected),
                tooltip: pinned.contains(_selected)
                    ? 'Unpin interest'
                    : 'Pin interest',
                icon: Icon(
                  pinned.contains(_selected)
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                  size: 20,
                ),
              ),
              TagMenuButton(
                tag: _selected,
                interest: _selected,
                onBlocked: () {
                  final navigator = Navigator.of(context);
                  if (navigator.canPop()) navigator.pop();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: TagFeedView(key: ValueKey(_selected), tag: _selected),
        ),
      ],
    );
  }
}

class _InterestsMenu extends StatelessWidget {
  const _InterestsMenu({
    required this.selected,
    required this.pinned,
    required this.onHome,
    required this.onSelect,
    required this.onPin,
  });

  final String selected;
  final Set<String> pinned;
  final VoidCallback onHome;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onPin;

  @override
  Widget build(BuildContext context) {
    final pinnedList = _interests.where(pinned.contains).toList();
    final unpinnedList = _interests
        .where((tag) => !pinned.contains(tag))
        .toList();
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        DrawerHeader(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'Interests',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Long-press or tap the pin to move an interest into Pinned.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onPrimaryContainer
                      .withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
        ListTile(
          leading: const Icon(Icons.home_outlined),
          title: const Text('Home'),
          onTap: onHome,
        ),
        const Divider(height: 1),
        if (pinnedList.isNotEmpty) ...[
          const _SectionLabel('Pinned'),
          for (final tag in pinnedList)
            _InterestTile(
              tag: tag,
              selected: tag == selected,
              pinned: true,
              onTap: () => onSelect(tag),
              onPin: () => onPin(tag),
            ),
          const Divider(height: 1),
        ],
        if (unpinnedList.isNotEmpty) ...[
          const _SectionLabel('All interests'),
          for (final tag in unpinnedList)
            _InterestTile(
              tag: tag,
              selected: tag == selected,
              pinned: false,
              onTap: () => onSelect(tag),
              onPin: () => onPin(tag),
            ),
        ],
      ],
    );
  }
}

class _InterestTile extends StatelessWidget {
  const _InterestTile({
    required this.tag,
    required this.selected,
    required this.pinned,
    required this.onTap,
    required this.onPin,
  });

  final String tag;
  final bool selected;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      selected: selected,
      leading: Icon(_interestIcons[tag] ?? Icons.tag, size: 20),
      title: Text(tag, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        onPressed: onPin,
        tooltip: pinned ? 'Unpin' : 'Pin',
        visualDensity: VisualDensity.compact,
        icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined, size: 18),
      ),
      onTap: onTap,
      onLongPress: onPin,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.outline,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
