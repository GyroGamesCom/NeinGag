import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'ui/shell.dart';
import 'ui/theme/app_theme.dart';

class NeinGagApp extends StatelessWidget {
  const NeinGagApp({super.key});

  /// A translucent black layer that lowers the apparent brightness of the
  /// whole app without touching the system brightness.
  static const _dimColor = Color(0x99000000);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return MaterialApp(
      title: 'NeinGag',
      debugShowCheckedModeBanner: false,
      themeMode: app.settings.themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      builder: (context, child) {
        // The builder context sits below MaterialApp's theme, so this is the
        // resolved brightness for the light/dark/automatic theme mode.
        final darkThemeActive = Theme.of(context).brightness == Brightness.dark;
        final dimmed = app.settings.dimScreenActive(darkThemeActive);
        return Stack(
          fit: StackFit.expand,
          children: [
            child ?? const SizedBox.shrink(),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: dimmed ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: const ColoredBox(color: _dimColor),
              ),
            ),
          ],
        );
      },
      home: const RootShell(),
    );
  }
}
