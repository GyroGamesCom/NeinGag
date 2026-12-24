import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'app.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache
    ..maximumSize = 300
    ..maximumSizeBytes = 80 << 20;
  // The default of half a second makes feed videos start and stop noticeably
  // after they scrolled in or out of view.
  VisibilityDetectorController.instance.updateInterval = const Duration(
    milliseconds: 100,
  );
  final state = AppState();
  await state.init();
  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const NeinGagApp(),
    ),
  );
}
