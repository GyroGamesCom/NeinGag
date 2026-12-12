import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';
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
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  String _selected = 'funny';

  /// The narrow-screen drawer opens once, right after the page is built, so
  /// tapping Interests in the main menu lands on the list of interests instead
  /// of an arbitrary first interest.
  bool _menuOpened = false;

  void _goHome() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _select(String tag, {required bool closeDrawer}) {
    setState(() => _selected = tag);
    if (closeDrawer) Navigator.of(context).pop();
  }

  Future<void> _addInterest(AppState app, {required bool closeDrawer}) async {
    final input = await showDialog<String>(
      context: context,
      builder: (_) => const _AddInterestDialog(),
    );
    if (input == null || !mounted) return;

    final value = SettingsStore.cleanCustomInterest(input);
    if (value.isEmpty) return;
    final lower = SettingsStore.normalizeInterest(value);
    final exists = [
      ..._interests,
      ...app.settings.customInterests,
    ].any((tag) => SettingsStore.normalizeInterest(tag) == lower);
    final messenger = ScaffoldMessenger.of(context);
    if (exists) {
      messenger.showSnackBar(
        SnackBar(content: Text('Interest #$value is already in the list')),
      );
      return;
    }

    await app.addCustomInterest(value);
    if (!mounted) return;
    _select(value, closeDrawer: closeDrawer);
    messenger.showSnackBar(SnackBar(content: Text('Interest #$value added')));
  }

  Future<void> _removeInterest(AppState app, String tag) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove #$tag?'),
        content: const Text(
          'The interest disappears from the menu. You can add it again at any '
          'time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await app.removeCustomInterest(tag);
    if (!mounted) return;
    if (_selected == tag) setState(() => _selected = _interests.first);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Interest #$tag removed')));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        if (!wide && !_menuOpened) {
          _menuOpened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scaffoldKey.currentState?.openDrawer();
          });
        }
        final menu = _InterestsMenu(
          selected: _selected,
          pinned: app.settings.pinnedInterests,
          custom: app.settings.customInterests,
          onHome: _goHome,
          onSelect: (tag) => _select(tag, closeDrawer: !wide),
          onPin: app.togglePinnedInterest,
          onAdd: () => _addInterest(app, closeDrawer: !wide),
          onRemove: (tag) => _removeInterest(app, tag),
        );
        return Scaffold(
          key: _scaffoldKey,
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
    final isPinned = pinned.any(
      (tag) =>
          SettingsStore.normalizeInterest(tag) ==
          SettingsStore.normalizeInterest(_selected),
    );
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
                tooltip: isPinned ? 'Unpin interest' : 'Pin interest',
                icon: Icon(
                  isPinned ? Icons.push_pin : Icons.push_pin_outlined,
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
    required this.custom,
    required this.onHome,
    required this.onSelect,
    required this.onPin,
    required this.onAdd,
    required this.onRemove,
  });

  final String selected;
  final Set<String> pinned;

  /// User-defined interests from the settings store.
  final List<String> custom;
  final VoidCallback onHome;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onPin;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  bool _isPinned(String tag) {
    final normalized = SettingsStore.normalizeInterest(tag);
    return pinned.any(
      (pinnedTag) => SettingsStore.normalizeInterest(pinnedTag) == normalized,
    );
  }

  bool _isCustom(String tag) {
    final normalized = SettingsStore.normalizeInterest(tag);
    return custom.any(
      (customTag) => SettingsStore.normalizeInterest(customTag) == normalized,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Skip custom entries that duplicate a built-in interest, so an older
    // saved list cannot render the same row twice.
    final customTags = [
      for (final tag in custom)
        if (!_interests.any(
          (builtin) =>
              SettingsStore.normalizeInterest(builtin) ==
              SettingsStore.normalizeInterest(tag),
        ))
          tag,
    ];
    final all = [..._interests, ...customTags];
    final pinnedList = all.where(_isPinned).toList();
    final unpinnedList = all.where((tag) => !_isPinned(tag)).toList();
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
        ListTile(
          dense: true,
          leading: const Icon(Icons.add_circle_outline_rounded, size: 20),
          title: const Text('Add interest'),
          subtitle: const Text('e.g. GTA6'),
          onTap: onAdd,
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
              onRemove: _isCustom(tag) ? () => onRemove(tag) : null,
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
              onRemove: _isCustom(tag) ? () => onRemove(tag) : null,
            ),
        ],
        const SizedBox(height: 12),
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
    this.onRemove,
  });

  final String tag;
  final bool selected;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onPin;

  /// Set for user-defined interests only; built-ins cannot be removed.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      selected: selected,
      leading: Icon(_interestIcons[tag] ?? Icons.tag, size: 20),
      title: Text(tag, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onPin,
            tooltip: pinned ? 'Unpin' : 'Pin',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              pinned ? Icons.push_pin : Icons.push_pin_outlined,
              size: 18,
            ),
          ),
          if (onRemove != null)
            IconButton(
              onPressed: onRemove,
              tooltip: 'Remove interest',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
        ],
      ),
      onTap: onTap,
      onLongPress: onPin,
    );
  }
}

class _AddInterestDialog extends StatefulWidget {
  const _AddInterestDialog();

  @override
  State<_AddInterestDialog> createState() => _AddInterestDialogState();
}

class _AddInterestDialogState extends State<_AddInterestDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = SettingsStore.cleanCustomInterest(_controller.text);
    if (value.isEmpty) {
      setState(() => _error = 'Enter a name, like GTA6.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add interest'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.none,
        textInputAction: TextInputAction.done,
        maxLength: 30,
        decoration: InputDecoration(
          labelText: 'Interest',
          hintText: 'GTA6',
          prefixText: '#',
          errorText: _error,
          helperText: 'Posts are loaded from the matching 9GAG tag.',
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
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
