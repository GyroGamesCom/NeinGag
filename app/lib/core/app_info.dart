import 'package:package_info_plus/package_info_plus.dart';

/// Package info of the running build, resolved once per process.
///
/// The platform lookup is asynchronous on first call, so widgets await this
/// future instead of querying the channel on every build. Desktop and test
/// runs without the plugin registered fail here; callers treat that as "no
/// version to show".
Future<PackageInfo>? _packageInfo;

Future<PackageInfo> appPackageInfo() =>
    _packageInfo ??= PackageInfo.fromPlatform();

/// One-line version label, e.g. `Version 1.1.0 (2)`.
String formatAppVersion(PackageInfo info) {
  final build = info.buildNumber.trim();
  return build.isEmpty
      ? 'Version ${info.version}'
      : 'Version ${info.version} ($build)';
}
