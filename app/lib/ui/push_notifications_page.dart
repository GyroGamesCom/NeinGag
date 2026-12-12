import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/log.dart';
import '../core/settings.dart';
import '../state/app_state.dart';
import 'login_page.dart';

/// Mirrors the original 9GAG app's Push notifications screen.
///
/// The per-type categories at the top come from the 9GAG account's
/// `user-push-settings` endpoint. The reminders below are local preferences,
/// like the original client's SharedPreferences toggles. "Turn off all" gates
/// every switch and restores the previous mix when it is turned back off.
class PushNotificationsPage extends StatefulWidget {
  const PushNotificationsPage({super.key});

  @override
  State<PushNotificationsPage> createState() => _PushNotificationsPageState();
}

class _PushNotificationsPageState extends State<PushNotificationsPage> {
  bool _loading = false;
  bool _syncing = false;
  String? _error;
  Map<String, String> _types = {};
  Map<String, int> _server = {};

  static final _localLabels = {
    for (final spec in notificationSettingSpecs) spec.label.toLowerCase(),
  };

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _types = Map.of(app.settings.pushNotificationTypes);
    _server = Map.of(app.settings.pushNotificationSettings);
    _loading = app.isLoggedIn;
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
        _types = {};
        _server = {};
      });
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await app.loadPushNotificationSettings();
      if (!mounted) return;
      setState(() {
        _types = data.types;
        _server = data.settings;
        _loading = false;
      });
      await _applyAllOffToServer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// If "Turn off all" was enabled before this page (or while logged out), make
  /// sure the server values are off too, keeping a backup for the way back.
  Future<void> _applyAllOffToServer() async {
    final app = context.read<AppState>();
    if (!mounted ||
        !app.isLoggedIn ||
        !app.settings.notificationsOffAll ||
        _server.isEmpty) {
      return;
    }

    if (app.settings.pushNotificationBackup.isEmpty) {
      await app.settings.setPushNotificationBackup(_server);
    }
    if (_server.values.every((value) => value == 0)) return;

    final off = {for (final key in _server.keys) key: 0};
    if (!mounted) return;
    setState(() => _server = off);
    try {
      await app.updatePushNotificationSettings(off);
    } catch (e) {
      // The local master switch stays on; the next load retries the sync.
      logError('Failed to save push notification settings: $e');
    }
  }

  Future<void> _toggleAll(bool value) async {
    final app = context.read<AppState>();
    if (value) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Turn off all notifications?'),
          content: const Text(
            'Every push notification type and reminder will be switched off. '
            'You can turn them back on at any time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Turn off all'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    await app.setNotificationsOffAll(value);
    if (!mounted || !app.isLoggedIn) return;

    if (value) {
      final backup = _server.isNotEmpty
          ? Map<String, int>.of(_server)
          : Map<String, int>.of(app.settings.pushNotificationSettings);
      if (backup.isEmpty) return;
      await app.settings.setPushNotificationBackup(backup);
      final off = {for (final key in backup.keys) key: 0};
      if (!mounted) return;
      setState(() => _server = off);
      await _syncServer(
        off,
        failure:
            'Notifications are off on this device, but 9GAG could not be '
            'updated. They will sync next time.',
      );
    } else {
      final backup = app.settings.pushNotificationBackup;
      if (backup.isEmpty) return;
      if (!mounted) return;
      setState(() => _server = Map<String, int>.of(backup));
      final synced = await _syncServer(
        backup,
        failure:
            'Your choices are restored on this device, but 9GAG could not be '
            'updated. They will sync next time.',
      );
      if (synced) await app.settings.clearPushNotificationBackup();
    }
  }

  Future<void> _toggleServer(String key, bool value) async {
    final previous = Map<String, int>.of(_server);
    setState(() => _server[key] = value ? 1 : 0);
    final synced = await _syncServer(
      _server,
      failure: 'Could not update that notification setting. Try again.',
    );
    if (!synced && mounted) {
      setState(() => _server = previous);
    }
  }

  Future<bool> _syncServer(
    Map<String, int> values, {
    required String failure,
  }) async {
    final app = context.read<AppState>();
    if (mounted) setState(() => _syncing = true);
    try {
      await app.updatePushNotificationSettings(Map<String, int>.of(values));
      return true;
    } catch (e) {
      logError('Failed to save push notification settings: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure)));
      }
      return false;
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _toggleOption(NotificationSettingSpec spec, bool value) async {
    await context.read<AppState>().setNotificationOption(spec.id, value);
  }

  Future<void> _openLogin() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final allOff = app.settings.notificationsOffAll;
    final serverEntries = [
      for (final entry in _types.entries)
        if (!_localLabels.contains(entry.value.toLowerCase())) entry,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Push notifications')),
      body: ListView(
        children: [
          SwitchListTile(
            secondary: Icon(
              allOff
                  ? Icons.notifications_off_outlined
                  : Icons.notifications_active_outlined,
            ),
            title: const Text('Turn off all'),
            subtitle: Text(
              allOff
                  ? 'All push notifications are off. Turn this off to restore '
                        'your choices.'
                  : 'Switch off every push notification type and reminder at '
                        'once.',
            ),
            value: allOff,
            onChanged: _syncing ? null : _toggleAll,
          ),
          if (allOff)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'The individual switches below are locked while Turn off all '
                'is on.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          const Divider(),
          const _Header('9GAG account'),
          if (!app.isLoggedIn)
            ListTile(
              leading: const Icon(Icons.login),
              title: const Text('Log in to load your notification types'),
              subtitle: const Text(
                'Comments, upvotes, mentions and the other account '
                'notifications are managed by 9GAG.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openLogin,
            )
          else ...[
            if (_loading)
              const ListTile(
                leading: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: Text('Loading notification types…'),
              )
            else if (_error != null)
              ListTile(
                leading: const Icon(Icons.cloud_off),
                title: const Text('Could not load 9GAG notifications'),
                subtitle: Text(_error!),
                trailing: TextButton(
                  onPressed: _load,
                  child: const Text('Retry'),
                ),
              ),
            if (!_loading && _error == null && serverEntries.isEmpty)
              const ListTile(
                leading: Icon(Icons.check_circle_outline),
                title: Text('No extra notification types'),
                subtitle: Text(
                  '9GAG did not return any account notification categories '
                  'for this account.',
                ),
              )
            else if (serverEntries.isNotEmpty)
              for (final entry in serverEntries)
                SwitchListTile(
                  title: Text(entry.value),
                  subtitle: const Text('Push notification from 9GAG'),
                  value: !allOff && (_server[entry.key] ?? 0) == 1,
                  onChanged: allOff || _syncing
                      ? null
                      : (value) => _toggleServer(entry.key, value),
                ),
          ],
          const Divider(),
          const _Header('Reminders'),
          for (final spec in notificationSettingSpecs)
            SwitchListTile(
              title: Text(spec.label),
              subtitle: Text(
                allOff ? 'Off because Turn off all is on.' : spec.description,
              ),
              value: app.settings.isNotificationOptionEnabled(spec.id),
              onChanged: allOff ? null : (value) => _toggleOption(spec, value),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
