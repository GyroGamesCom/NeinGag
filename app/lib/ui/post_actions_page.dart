import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/action_layout.dart';
import '../core/settings.dart';
import '../state/app_state.dart';

class PostActionsPage extends StatefulWidget {
  const PostActionsPage({super.key});

  @override
  State<PostActionsPage> createState() => _PostActionsPageState();
}

class _PostActionsPageState extends State<PostActionsPage> {
  final _canvasKey = GlobalKey();
  final Map<String, GlobalKey> _chipKeys = {
    for (final spec in postActionSpecs) spec.id: GlobalKey(),
  };
  late final AppState _app;
  late Map<String, double> _x;
  String? _draggingId;
  double _dragStartX = 0;
  bool _dragMoved = false;
  bool _normalizeScheduled = false;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _x = _readPositions();
  }

  Map<String, double> _readPositions() => {
    for (final spec in postActionSpecs)
      spec.id: _app.settings.actionXFor(spec.id),
  };

  Future<void> _reset() async {
    await _app.resetPostActions();
    if (!mounted) return;
    setState(() => _x = _readPositions());
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Post buttons reset')));
  }

  void _onDragStart(String id) {
    HapticFeedback.selectionClick();
    _dragStartX = _x[id] ?? 0;
    _dragMoved = false;
    setState(() => _draggingId = id);
  }

  void _onDragUpdate(String id, DragUpdateDetails details) {
    final canvas = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    final chip =
        _chipKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null || chip == null) return;
    final freeX = canvas.size.width - chip.size.width;
    if (freeX <= 0) return;
    _dragMoved = true;
    setState(() {
      _x[id] = ((_x[id] ?? 0) + details.delta.dx / freeX).clamp(0.0, 1.0);
    });
  }

  void _onDragEnd(String id) {
    if (!_dragMoved) {
      setState(() => _draggingId = null);
      return;
    }
    final laidOut = _snapLayout(id);
    if (laidOut == null) {
      setState(() {
        _draggingId = null;
        _x[id] = _dragStartX;
      });
      return;
    }
    final before = Map<String, double>.of(_x);
    setState(() {
      _draggingId = null;
      _x = {..._x, ...laidOut};
    });
    HapticFeedback.lightImpact();
    for (final entry in laidOut.entries) {
      if ((entry.value - (before[entry.key] ?? 0)).abs() > 0.0001) {
        _app.setPostActionX(entry.key, entry.value);
      }
    }
  }

  /// Snaps the dragged button to the 8px grid, then reflows the whole row so
  /// it always fits without stacking. Other buttons shift to make room.
  Map<String, double>? _snapLayout(String id) {
    final canvas = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null) return null;
    final totalWidth = canvas.size.width;

    final widths = <String, double>{};
    for (final spec in postActionSpecs) {
      if (!_app.settings.isActionVisible(spec.id)) continue;
      final box =
          _chipKeys[spec.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) widths[spec.id] = box.size.width;
    }
    final draggedWidth = widths[id];
    if (draggedWidth == null) return null;

    final travel = totalWidth - draggedWidth;
    if (travel <= 0) return {id: 0};

    final desired = <String, double>{
      for (final spec in postActionSpecs)
        if (widths[spec.id] != null)
          spec.id: (_x[spec.id] ?? 0) * (totalWidth - widths[spec.id]!),
    };
    desired[id] =
        ((_x[id] ?? 0) * travel / postActionSnapStep).roundToDouble() *
        postActionSnapStep;
    desired[id] = desired[id]!.clamp(0.0, travel).toDouble();

    final lefts = resolvePostActionLefts(
      widths: widths,
      desiredLefts: desired,
      totalWidth: totalWidth,
    );

    final result = <String, double>{};
    for (final spec in postActionSpecs) {
      final width = widths[spec.id];
      if (width == null) continue;
      final free = totalWidth - width;
      result[spec.id] = free <= 0
          ? 0
          : (lefts[spec.id]! / free).clamp(0.0, 1.0).toDouble();
    }
    return result;
  }

  /// Re-flows saved positions after the first layout so a new size, a hidden
  /// button or positions saved by an older build can never stack chips.
  void _scheduleNormalize() {
    if (_normalizeScheduled || _draggingId != null) return;
    _normalizeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _normalizeScheduled = false;
      if (!mounted || _draggingId != null) return;
      _normalize();
    });
  }

  void _normalize() {
    final canvas = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null) return;
    final totalWidth = canvas.size.width;

    final widths = <String, double>{};
    for (final spec in postActionSpecs) {
      if (!_app.settings.isActionVisible(spec.id)) continue;
      final box =
          _chipKeys[spec.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) widths[spec.id] = box.size.width;
    }
    if (widths.isEmpty) return;

    final desired = <String, double>{
      for (final id in widths.keys)
        id: (_x[id] ?? 0) * (totalWidth - widths[id]!),
    };
    final lefts = resolvePostActionLefts(
      widths: widths,
      desiredLefts: desired,
      totalWidth: totalWidth,
    );

    final before = Map<String, double>.of(_x);
    final adjusted = <String, double>{};
    for (final id in widths.keys) {
      final travel = totalWidth - widths[id]!;
      adjusted[id] = travel <= 0
          ? 0
          : (lefts[id]! / travel).clamp(0.0, 1.0).toDouble();
    }
    final changed = [
      for (final id in adjusted.keys)
        if ((adjusted[id]! - (before[id] ?? 0)).abs() > 0.0001) id,
    ];
    if (changed.isEmpty) return;

    setState(() => _x = {..._x, ...adjusted});
    for (final id in changed) {
      _app.setPostActionX(id, adjusted[id]!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final settings = app.settings;
    final theme = Theme.of(context);

    _scheduleNormalize();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Post buttons'),
        actions: [TextButton(onPressed: _reset, child: const Text('Reset'))],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Drag to arrange',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.swap_horiz,
                          size: 18,
                          color: theme.colorScheme.outline,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      key: _canvasKey,
                      height: 64,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          for (final spec in postActionSpecs)
                            if (settings.isActionVisible(spec.id))
                              AnimatedAlign(
                                duration: _draggingId == null
                                    ? const Duration(milliseconds: 140)
                                    : Duration.zero,
                                curve: Curves.easeOutCubic,
                                alignment: FractionalOffset(
                                  _x[spec.id] ?? 0,
                                  0.5,
                                ),
                                child: GestureDetector(
                                  key: _chipKeys[spec.id],
                                  behavior: HitTestBehavior.opaque,
                                  onPanStart: (_) => _onDragStart(spec.id),
                                  onPanUpdate: (details) =>
                                      _onDragUpdate(spec.id, details),
                                  onPanEnd: (_) => _onDragEnd(spec.id),
                                  onPanCancel: () => _onDragEnd(spec.id),
                                  child: _chip(spec, theme),
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Drag a button left or right. It snaps into place and '
                      'buttons never overlap. Positions are saved '
                      'automatically.',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
              children: [
                for (final spec in postActionSpecs)
                  Card(
                    child: SwitchListTile(
                      secondary: Icon(spec.icon),
                      title: Text(spec.label),
                      subtitle: Text(
                        settings.isActionVisible(spec.id)
                            ? 'Shown in the action row'
                            : 'Hidden',
                      ),
                      value: settings.isActionVisible(spec.id),
                      onChanged: (value) =>
                          app.setPostActionVisible(spec.id, value),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(PostActionSpec spec, ThemeData theme) {
    final highlighted = _draggingId == spec.id;
    final hasCount =
        spec.id == 'up' || spec.id == 'down' || spec.id == 'comments';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.symmetric(
        horizontal: hasCount ? 8 : 10,
        vertical: hasCount ? 6 : 10,
      ),
      decoration: BoxDecoration(
        color: highlighted
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted ? theme.colorScheme.primary : theme.dividerColor,
          width: highlighted ? 1.5 : 1,
        ),
        boxShadow: highlighted
            ? const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(spec.icon, size: 20),
          if (hasCount) ...[
            const SizedBox(width: 4),
            const Text('1.2k', style: TextStyle(fontSize: 12)),
          ],
        ],
      ),
    );
  }
}
