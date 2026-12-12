import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'log.dart';

/// Home-screen icons the user can pick in Settings. The [name] is shared with
/// the native side (AppIconSwitcher.kt / AppDelegate.swift).
enum AppIconChoice {
  auto('Auto', 'Red by day, midnight in dark mode'),
  red('Red', 'White cat on red'),
  midnight('Midnight', 'Orange cat on midnight blue'),
  cream('Cream', 'Black cat on cream'),
  black('Black', 'Cream cat on black');

  const AppIconChoice(this.label, this.description);

  final String label;
  final String description;

  String get previewAsset => 'assets/app_icons/$name.png';

  static AppIconChoice fromName(String? name) => AppIconChoice.values
      .firstWhere((c) => c.name == name, orElse: () => AppIconChoice.auto);
}

/// Reads and changes the app's home-screen icon.
class AppIcon {
  static const _channel = MethodChannel('neingag/app_icon');

  static bool get _platformHasIcons =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  static Future<bool> isSupported() async {
    if (!_platformHasIcons) return false;
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      logError('app icon support check failed: $e');
      return false;
    }
  }

  static Future<AppIconChoice> current() async {
    final name = await _channel.invokeMethod<String>('get');
    return AppIconChoice.fromName(name);
  }

  /// On iOS the icon changes at once (iOS shows its own confirmation). On
  /// Android it changes when the app goes to the background.
  static Future<void> set(AppIconChoice choice) =>
      _channel.invokeMethod<bool>('set', {'icon': choice.name});
}
