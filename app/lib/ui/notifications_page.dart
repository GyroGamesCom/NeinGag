import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/app_state.dart';
import 'widgets.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      setState(() => _loading = false);
      return;
    }
    try {
      final data = await app.api.notifications();
      final raw =
          data['items'] ??
          data['notifs'] ??
          data['notifications'] ??
          data['data'];
      final items = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) items.add(item.cast<String, dynamic>());
        }
      }
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _text(Map<String, dynamic> item) {
    for (final key in ['title', 'message', 'text', 'content']) {
      final v = item[key];
      if (v is String && v.isNotEmpty) return v;
    }
    return item['type']?.toString() ?? 'Notification';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: !app.isLoggedIn
          ? const EmptyState(
              icon: Icons.notifications_off_outlined,
              message: 'Log in to see your notifications.',
            )
          : _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return const EmptyState(
        message: 'No notifications yet.',
        icon: Icons.notifications_none,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final item = _items[i];
          final url = item['url']?.toString() ?? '';
          return ListTile(
            leading: const Icon(Icons.notifications),
            title: Text(
              _text(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(item['type']?.toString() ?? ''),
            onTap: url.isEmpty
                ? null
                : () => launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
          );
        },
      ),
    );
  }
}
