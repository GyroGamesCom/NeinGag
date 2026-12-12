/// Short relative time like the feed: 5y, 3d, 2h, 9m, now.
String relativeTime(int seconds) {
  if (seconds <= 0) return '';
  final diff = DateTime.now().difference(
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
  );
  if (diff.inDays >= 365) return '${(diff.inDays / 365).floor()}y';
  if (diff.inDays >= 1) return '${diff.inDays}d';
  if (diff.inHours >= 1) return '${diff.inHours}h';
  if (diff.inMinutes >= 1) return '${diff.inMinutes}m';
  return 'now';
}
