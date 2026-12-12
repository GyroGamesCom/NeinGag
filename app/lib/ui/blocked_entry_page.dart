import 'package:flutter/material.dart';

import 'widgets.dart';

/// Shared editor for blocked titles and blocked tags. Both lists are simple
/// strings, support adding several comma-separated entries at once and remove
/// one entry per row.
class BlockedEntryPage extends StatefulWidget {
  const BlockedEntryPage({
    super.key,
    required this.title,
    required this.hint,
    required this.guideline,
    required this.emptyMessage,
    required this.icon,
    required this.load,
    required this.add,
    required this.remove,
  });

  final String title;
  final String hint;
  final String guideline;
  final String emptyMessage;
  final IconData icon;
  final Future<List<String>> Function() load;
  final Future<List<String>> Function(List<String> values) add;
  final Future<void> Function(String value) remove;

  @override
  State<BlockedEntryPage> createState() => _BlockedEntryPageState();
}

class _BlockedEntryPageState extends State<BlockedEntryPage> {
  final TextEditingController _input = TextEditingController();
  final Set<String> _removing = {};
  List<String> _items = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.load();
      if (mounted) {
        setState(() {
          _items = List.of(items)..sort();
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  List<String> _parseInput() {
    final seen = <String>{};
    final values = <String>[];
    for (final part in _input.text.split(',')) {
      final value = part.trim();
      if (value.isEmpty) continue;
      if (seen.add(value.toLowerCase())) values.add(value);
    }
    return values;
  }

  Future<void> _add() async {
    if (_saving) return;
    final values = _parseInput();
    if (values.isEmpty) {
      _showMessage('Enter a word, phrase or tag first');
      return;
    }
    setState(() => _saving = true);
    try {
      final items = await widget.add(values);
      if (!mounted) return;
      setState(() {
        _items = List.of(items)..sort();
        _saving = false;
      });
      _input.clear();
      FocusScope.of(context).unfocus();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(e.toString());
    }
  }

  Future<void> _remove(String value) async {
    if (_removing.contains(value)) return;
    setState(() => _removing.add(value));
    try {
      await widget.remove(value);
      if (!mounted) return;
      setState(() {
        _items.remove(value);
        _removing.remove(value);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _removing.remove(value));
      _showMessage(e.toString());
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _input,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _add(),
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: Icon(widget.icon, size: 20),
                suffixIcon: _saving
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        onPressed: _add,
                        tooltip: 'Add',
                        icon: const Icon(Icons.add),
                      ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.guideline,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return ErrorState(message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 48),
          EmptyState(message: widget.emptyMessage, icon: widget.icon),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final value = _items[index];
          final removing = _removing.contains(value);
          return ListTile(
            leading: Icon(widget.icon),
            title: Text(value),
            trailing: IconButton(
              onPressed: removing ? null : () => _remove(value),
              tooltip: 'Remove',
              icon: removing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline),
            ),
          );
        },
      ),
    );
  }
}
