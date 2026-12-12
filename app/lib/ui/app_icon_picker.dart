import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_icon.dart';
import '../core/log.dart';

/// Settings section that lets the user choose the home-screen icon. Hides
/// itself on platforms that can't change the icon.
class AppIconPicker extends StatefulWidget {
  const AppIconPicker({super.key, this.frame});

  /// Wraps the picker (for example in a settings section) when the platform
  /// supports switching icons. Nothing is shown at all when it does not.
  final Widget Function(Widget picker)? frame;

  @override
  State<AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<AppIconPicker> {
  bool _supported = false;
  AppIconChoice? _selected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final supported = await AppIcon.isSupported();
    AppIconChoice? current;
    if (supported) {
      try {
        current = await AppIcon.current();
      } catch (e) {
        logError('could not read app icon: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _supported = supported;
      _selected = current ?? AppIconChoice.auto;
    });
  }

  Future<void> _choose(AppIconChoice choice) async {
    if (_busy || choice == _selected) return;
    final previous = _selected;
    setState(() {
      _busy = true;
      _selected = choice;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppIcon.set(choice);
      if (defaultTargetPlatform == TargetPlatform.android) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'The new icon appears on your home screen after you leave the app.',
              ),
            ),
          );
      }
    } catch (e) {
      logError('could not change app icon: $e');
      if (mounted) setState(() => _selected = previous);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not change the app icon')),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported || _selected == null) return const SizedBox.shrink();
    final selected = _selected!;
    final picker = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              for (final choice in AppIconChoice.values)
                _IconTile(
                  choice: choice,
                  selected: choice == selected,
                  onTap: () => _choose(choice),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            selected.description,
            style: TextStyle(
              fontSize: 12.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    return widget.frame?.call(picker) ?? picker;
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.choice,
    required this.selected,
    required this.onTap,
  });

  final AppIconChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const size = 60.0;
    return Semantics(
      button: true,
      selected: selected,
      label: '${choice.label} app icon',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(size * 0.225 + 4),
                  border: Border.all(
                    color: selected ? scheme.primary : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(size * 0.225),
                  child: Image.asset(
                    choice.previewAsset,
                    width: size,
                    height: size,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                choice.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? scheme.primary : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
