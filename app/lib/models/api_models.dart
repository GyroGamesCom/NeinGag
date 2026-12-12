import 'models.dart';

class CommentPage {
  final List<Comment> comments;
  final String? next;
  const CommentPage(this.comments, this.next);
}

/// A file that has been uploaded to the comment media service and is ready to
/// be attached to a new comment or reply.
///
/// `sourceMeta` is the compact JSON object returned by `/v1/media.json`; the
/// comment endpoint expects it inside a one-element JSON array.
class CommentMediaUpload {
  const CommentMediaUpload({required this.sourceMeta, required this.hash});

  final String sourceMeta;
  final String hash;

  String get userMedia => '[$sourceMeta]';
}

/// Upload allowance returned by `GET /v2/post-quota`.
class UploadQuota {
  final int quota;
  final int limit;
  final int wait;
  final int cooldown;

  const UploadQuota({
    this.quota = 0,
    this.limit = 0,
    this.wait = 0,
    this.cooldown = 0,
  });

  bool get canUpload => quota > 0;

  DateTime? get nextUploadAt =>
      wait > 0 ? DateTime.now().add(Duration(seconds: wait)) : null;
}

/// Push categories and their on/off state returned by
/// `GET /v2/user-push-settings/locale/{locale}`.
class UserPushSettings {
  const UserPushSettings({this.types = const {}, this.settings = const {}});

  /// Category key -> human-readable label, in the order 9GAG returned them.
  final Map<String, String> types;

  /// Category key -> 1 (on) or 0 (off).
  final Map<String, int> settings;

  factory UserPushSettings.fromData(Map<String, dynamic> data) {
    final types = <String, String>{};
    final rawTypes = data['types'];
    if (rawTypes is Map) {
      for (final entry in rawTypes.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (key.isNotEmpty && value is String && value.trim().isNotEmpty) {
          types[key] = value.trim();
        }
      }
    }

    final settings = <String, int>{};
    final rawSettings = data['settings'];
    if (rawSettings is Map) {
      for (final entry in rawSettings.entries) {
        final key = entry.key.toString();
        if (key.isEmpty) continue;
        settings[key] = switch (entry.value) {
          num value => value.toInt() == 1 ? 1 : 0,
          String value => value.trim() == '1' ? 1 : 0,
          bool value => value ? 1 : 0,
          _ => 0,
        };
      }
    }

    return UserPushSettings(types: types, settings: settings);
  }
}
