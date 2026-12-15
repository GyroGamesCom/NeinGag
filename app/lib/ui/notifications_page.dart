import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../models/models.dart';
import '../models/relative_time.dart';
import '../state/app_state.dart';
import 'page_routes.dart';
import 'post_detail_page.dart';
import 'widgets.dart';

/// The notification inbox, mirroring the 9GAG app.
///
/// The screen has the same two tabs as the original ("All" and "Mentions"),
/// groups related activity like 9GAG does, highlights unread items, and opens
/// the mentioned comment inside NeinGag instead of sending the reader to the
/// 9GAG website.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final List<NotificationItem> _items = [];
  final Set<String> _readIds = {};

  String? _nextKey;
  bool _loading = true;
  bool _loadingMore = false;
  bool _seenReported = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      setState(() => _loading = false);
      return;
    }
    // Opening the inbox clears the bell badge, just like the original app.
    // Do it before loading the list so the badge clears immediately even when
    // the list request is slow or fails; pull-to-refresh reports it again.
    if (!_seenReported || !showSpinner) {
      _seenReported = true;
      unawaited(app.markNotificationsSeen());
    }
    setState(() {
      if (showSpinner) _loading = true;
      _error = null;
    });
    try {
      final page = await app.api.notifications();
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _readIds.clear();
        _nextKey = page.hasMore ? page.nextKey : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (!mounted) return;
    final next = _nextKey;
    if (next == null || next.isEmpty || _loadingMore || _loading) return;
    final app = context.read<AppState>();
    setState(() => _loadingMore = true);
    try {
      final page = await app.api.notifications(nextKey: next);
      if (!mounted) return;
      setState(() {
        final known = _items.map((item) => item.id).toSet();
        for (final item in page.items) {
          if (known.add(item.id)) _items.add(item);
        }
        // Do not keep requesting the same cursor if the server made no
        // progress; an empty page at the current key is the end of the list.
        _nextKey = page.hasMore && page.nextKey != next ? page.nextKey : null;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Could not load more: $e')));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _markRead(NotificationItem item) {
    if (_readIds.contains(item.id)) return;
    setState(() => _readIds.add(item.id));
    if (item.isRead) return;
    unawaited(context.read<AppState>().markNotificationRead(item.id));
  }

  Future<void> _readAll() async {
    if (_items.isEmpty) return;
    final app = context.read<AppState>();
    setState(() {
      for (final item in _items) {
        _readIds.add(item.id);
      }
    });
    await app.markAllNotificationsRead();
  }

  Future<void> _openItem(NotificationItem item) async {
    _markRead(item);
    final post = item.post;
    if (post != null) {
      await Navigator.of(context).push(
        PostDetailRoute<void>(
          transition: item.commentId.isNotEmpty
              ? PostDetailTransition.comments
              : PostDetailTransition.standard,
          builder: (_) => PostDetailPage(
            post: post,
            initiallyComments: item.commentId.isNotEmpty,
            focusCommentId: item.commentId.isEmpty ? null : item.commentId,
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    await _showSystemNotification(item);
  }

  Future<void> _showSystemNotification(NotificationItem item) async {
    final theme = Theme.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(_typeIcon(item.type), color: theme.colorScheme.primary),
        title: Text(_typeTitle(item.type)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.image.isNotEmpty) ...[
              Center(
                child: CachedNetworkImage(
                  imageUrl: item.image,
                  cacheManager: AppImageCache.manager,
                  height: 120,
                  fit: BoxFit.contain,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(item.message.isEmpty ? item.wrapMessage : item.message),
            if (item.commentMessage.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                item.commentMessage,
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          actions: [
            if (app.isLoggedIn && _items.isNotEmpty)
              IconButton(
                tooltip: 'Read all',
                onPressed: _readAll,
                icon: const Icon(Icons.done_all),
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'All'),
              Tab(text: 'Mentions'),
            ],
          ),
        ),
        body: !app.isLoggedIn
            ? const EmptyState(
                icon: Icons.notifications_off_outlined,
                message: 'Log in to see your notifications.',
              )
            : _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ErrorState(message: _error!, onRetry: _load)
            : TabBarView(
                children: [
                  _list(context, _items),
                  _list(
                    context,
                    _items.where((item) => item.isMention).toList(),
                    emptyMessage: 'No mentions yet.',
                  ),
                ],
              ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<NotificationItem> items, {
    String emptyMessage = 'No notifications yet.',
  }) {
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.18),
            EmptyState(message: emptyMessage, icon: Icons.notifications_none),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length + (_nextKey != null ? 1 : 0),
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index >= items.length) {
            if (!_loadingMore) {
              // Building the footer is the pagination trigger; the guard in
              // [_loadMore] keeps it to one request at a time.
              WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
            }
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final item = items[index];
          return _NotificationRow(
            item: item,
            read: item.isRead || _readIds.contains(item.id),
            onTap: () => _openItem(item),
          );
        },
      ),
    );
  }

  static IconData _typeIcon(String type) {
    if (type == 'COMMENT' || type == 'COMMENT_REPLY') {
      return Icons.mode_comment_outlined;
    }
    if (type == 'COMMENT_MENTION') return Icons.alternate_email;
    if (type == 'COMMENT_UPVOTE' || type == 'UPVOTE') {
      return Icons.arrow_upward;
    }
    if (type == 'DOWNVOTE') return Icons.arrow_downward;
    if (type == 'FOLLOW_THREAD') return Icons.notifications_active_outlined;
    if (type == 'ACHIEVEMENT_UNLOCKED') return Icons.emoji_events_outlined;
    if (type == 'BILLING' || type == 'PRO' || type == 'COINS') {
      return Icons.workspace_premium_outlined;
    }
    if (type == 'POST_MODERATION') return Icons.shield_outlined;
    return Icons.notifications_none;
  }

  static String _typeTitle(String type) {
    return switch (type) {
      'BILLING' || 'PRO' => 'Membership',
      'ACHIEVEMENT_UNLOCKED' => 'Achievement unlocked',
      'POST_MODERATION' => 'Post moderation',
      'COINS' => 'Coins',
      'STREAK' => 'Streak',
      _ => 'Notification',
    };
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.item,
    required this.read,
    required this.onTap,
  });

  final NotificationItem item;
  final bool read;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unread = !read;
    final regular = theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    final secondary = theme.colorScheme.outline;
    final spans = _messageSpans(
      item.wrapMessage,
      regular.copyWith(color: theme.colorScheme.onSurface),
    );
    final time = relativeTime(item.timestamp);
    final thumb = item.post?.imageUrl ?? item.post?.posterUrl ?? '';

    return Material(
      color: unread
          ? theme.colorScheme.primary.withValues(alpha: 0.055)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _avatar(context),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      ...spans,
                      if (time.isNotEmpty)
                        TextSpan(
                          text: '  $time',
                          style: TextStyle(
                            color: secondary,
                            fontWeight: FontWeight.w400,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  style: regular,
                ),
              ),
              if (thumb.isNotEmpty) ...[
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 54,
                    height: 54,
                    child: CachedNetworkImage(
                      imageUrl: thumb,
                      cacheManager: AppImageCache.manager,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: secondary,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (unread) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 21),
                  child: SizedBox(
                    width: 8,
                    height: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar(BuildContext context) {
    final theme = Theme.of(context);
    final url = item.avatarUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 44,
        height: 44,
        child: url.isEmpty
            ? ColoredBox(
                color: theme.colorScheme.surfaceContainerHighest,
                child: Icon(
                  _NotificationsPageState._typeIcon(item.type),
                  size: 22,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            : CachedNetworkImage(
                imageUrl: url,
                cacheManager: AppImageCache.manager,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => ColoredBox(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Icon(
                    _NotificationsPageState._typeIcon(item.type),
                    size: 22,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
      ),
    );
  }

  /// Turns the `[name]` markers 9GAG puts around mentioned users into bold
  /// spans without the brackets, matching the original notification list.
  static List<TextSpan> _messageSpans(String text, TextStyle style) {
    final spans = <TextSpan>[];
    final pattern = RegExp(r'\[(.*?)\]');
    var last = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: style.copyWith(fontWeight: FontWeight.w700),
        ),
      );
      last = match.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }
}
