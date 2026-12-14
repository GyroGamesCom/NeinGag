import 'post.dart';
import 'user.dart';

/// One entry in the 9GAG notification list (`GET /v2/user-notifications`).
///
/// The API groups related activity (for example every upvote on the same
/// comment) into a single item: [users] keeps the people involved and
/// `suppData.totalCount` the real number. [wrapMessage] is the display text
/// with `[user]` markers around the names, exactly what the original app
/// renders in bold.
class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.type,
    required this.message,
    required this.wrapMessage,
    required this.timestamp,
    required this.isRead,
    required this.users,
    required this.post,
    required this.commentId,
    required this.commentMessage,
    required this.image,
    required this.totalCount,
  });

  final String id;
  final String type;

  /// Plain text version of the notification.
  final String message;

  /// Display text with `[name]` markers around mentioned users.
  final String wrapMessage;

  /// Unix timestamp in seconds.
  final int timestamp;
  final bool isRead;
  final List<AppUser> users;
  final Post? post;

  /// The comment this notification points at, when there is one.
  final String commentId;

  /// Preview of the comment text, when the notification is about a comment.
  final String commentMessage;

  /// Custom avatar/artwork supplied by 9GAG (achievements, moderation).
  final String image;

  /// Number of events rolled into this item (usually 1).
  final int totalCount;

  /// Notification types the original app shows in its "Mentions" tab.
  static const mentionTypes = {'COMMENT', 'COMMENT_REPLY', 'COMMENT_MENTION'};

  bool get isMention => mentionTypes.contains(type);

  bool get hasPost => post != null;

  /// Whether tapping this item should land on a comment.
  bool get opensComment => commentId.isNotEmpty && post != null;

  String get avatarUrl {
    if (image.isNotEmpty) return image;
    for (final user in users) {
      if (user.avatarUrl.isNotEmpty) return user.avatarUrl;
    }
    return '';
  }

  static int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _string(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final postJson = (json['post'] as Map?)?.cast<String, dynamic>();
    Post? post;
    if (postJson != null && postJson.isNotEmpty) {
      try {
        post = Post.fromJson(postJson);
      } catch (_) {
        post = null;
      }
    }

    final users = <AppUser>[];
    final rawUsers = json['users'];
    if (rawUsers is List) {
      for (final raw in rawUsers) {
        if (raw is Map) {
          users.add(AppUser.fromJson(raw.cast<String, dynamic>()));
        }
      }
    }

    final supp = (json['suppData'] as Map?)?.cast<String, dynamic>() ?? {};
    final message = _string(json, ['message', 'text']);
    final wrap = _string(json, ['wrap_message', 'wrapMessage', 'title']);

    return NotificationItem(
      id: _string(json, ['id']),
      type: _string(json, ['type']),
      message: message,
      wrapMessage: wrap.isEmpty ? message : wrap,
      timestamp: _int(json['timestamp']),
      isRead:
          json['isRead'] == true ||
          json['isRead'] == 1 ||
          json['isRead']?.toString() == '1',
      users: users,
      post: post,
      commentId: _string(supp, ['commentId']),
      commentMessage: _string(supp, ['commentMessage']),
      image: _string(supp, ['image']),
      totalCount: _int(supp['totalCount']),
    );
  }
}

/// A page of notifications together with the cursor for the next page.
class NotificationsPageData {
  const NotificationsPageData({
    required this.items,
    this.nextKey = '',
    this.didEndOfList = false,
  });

  final List<NotificationItem> items;
  final String nextKey;
  final bool didEndOfList;

  bool get hasMore => nextKey.isNotEmpty && !didEndOfList;

  /// Whether the page still contains a notification the user has not read.
  bool get hasUnread => items.any((item) => !item.isRead);

  factory NotificationsPageData.fromData(Map<String, dynamic> data) {
    final items = <NotificationItem>[];
    final raw = data['items'] ?? data['notifications'] ?? data['tags'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          items.add(NotificationItem.fromJson(item.cast<String, dynamic>()));
        }
      }
    }
    final nextKey = data['nextKey']?.toString() ?? '';
    final didEnd =
        data['didEndOfList'] == 1 ||
        data['didEndOfList'] == true ||
        data['didEndOfList']?.toString() == '1';
    return NotificationsPageData(
      items: items,
      nextKey: nextKey,
      didEndOfList: didEnd,
    );
  }
}
