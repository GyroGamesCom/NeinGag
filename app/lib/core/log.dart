import 'package:flutter/foundation.dart';

/// App-wide logger. All log output goes through here so level/tag/release
/// behaviour stays in one place.
void logError(String message) {
  debugPrint('NeinGag error: $message');
}
