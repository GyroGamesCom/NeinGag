import 'package:flutter/material.dart';

class PostActionSpec {
  const PostActionSpec(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;
}

const postActionSpecs = [
  PostActionSpec('up', 'Upvote', Icons.arrow_upward),
  PostActionSpec('down', 'Downvote', Icons.arrow_downward),
  PostActionSpec('comments', 'Comments', Icons.mode_comment_outlined),
  PostActionSpec('save', 'Bookmark', Icons.bookmark_border),
  PostActionSpec('browser', 'Open in browser', Icons.open_in_new),
];

/// A reminder toggle shown on the push-notification settings page.
class NotificationSettingSpec {
  const NotificationSettingSpec(
    this.id,
    this.label,
    this.description, {
    this.defaultValue = true,
  });

  final String id;
  final String label;
  final String description;
  final bool defaultValue;
}

/// The reminder toggles that the original app stores locally (as opposed to
/// the per-type push settings that live on the 9GAG account).
const notificationSettingSpecs = [
  NotificationSettingSpec(
    'upload_reminder',
    'Upload reminder',
    'Get a nudge when your upload quota is ready again.',
  ),
  NotificationSettingSpec(
    'suggested_sections',
    'Posts from suggested sections',
    'Posts from sections 9GAG suggests for you.',
  ),
  NotificationSettingSpec(
    'new_posts',
    'New posts available reminders',
    'Tells you when there are fresh posts waiting for you.',
  ),
  NotificationSettingSpec(
    'streak',
    '9GAG streak',
    'Reminds you to keep your daily streak going.',
  ),
  NotificationSettingSpec(
    'featured_post',
    'Featured post',
    'A featured post picked by 9GAG.',
  ),
];

String normalizeTag(String tag) => tag.trim().toLowerCase();

String normalizeInterest(String interest) => interest.trim().toLowerCase();
