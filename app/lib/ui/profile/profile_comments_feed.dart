import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../state/user_comments_controller.dart';
import '../page_routes.dart';
import '../post_detail_page.dart';
import '../widgets.dart';
import 'comment_history_card.dart';

/// Profile tab listing comments the user left across their recent posts.
class ProfileCommentsFeed extends StatefulWidget {
  const ProfileCommentsFeed({
    super.key,
    required this.user,
    required this.active,
  });

  final AppUser user;
  final bool active;

  @override
  State<ProfileCommentsFeed> createState() => _ProfileCommentsFeedState();
}

class _ProfileCommentsFeedState extends State<ProfileCommentsFeed>
    with AutomaticKeepAliveClientMixin {
  UserCommentsController? _controller;
  bool _started = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.active) _start();
  }

  @override
  void didUpdateWidget(ProfileCommentsFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_started) _start();
  }

  void _start() {
    if (_started) return;
    _started = true;
    final controller = UserCommentsController(
      api: context.read<AppState>().api,
      user: widget.user,
    );
    _controller = controller;
    controller.load();
    controller.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _openPost(Post post) {
    Navigator.of(context).push(
      PostDetailRoute<void>(
        transition: PostDetailTransition.standard,
        builder: (_) => PostDetailPage(post: post),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();

    if (controller.comments.isEmpty && controller.loading) {
      return _loadingView(controller);
    }
    if (controller.comments.isEmpty && controller.error != null) {
      return ErrorState(
        message: controller.error!,
        onRetry: () => controller.load(refresh: true),
      );
    }
    if (controller.comments.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 48),
          const EmptyState(
            message: 'No comments found in their recent posts.',
            icon: Icons.mode_comment_outlined,
          ),
          Center(
            child: TextButton(
              onPressed: () => controller.load(refresh: true),
              child: const Text('Search again'),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => controller.load(refresh: true),
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: controller.comments.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _summary(controller);
          final item = controller.comments[index - 1];
          return CommentHistoryCard(
            item: item,
            onTap: () => _openPost(item.post),
          );
        },
      ),
    );
  }

  Widget _loadingView(UserCommentsController controller) {
    final theme = Theme.of(context);
    final progress = controller.totalPosts == 0
        ? null
        : 'Scanning ${controller.scannedPosts}/${controller.totalPosts} posts';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Looking for ${widget.user.handle}’s comments…',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (progress != null) ...[
              const SizedBox(height: 6),
              Text(
                progress,
                style: TextStyle(
                  color: theme.colorScheme.outline,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summary(UserCommentsController controller) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          Text(
            '${controller.comments.length} comment${controller.comments.length == 1 ? '' : 's'}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(width: 8),
          if (controller.loading)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (!controller.done)
            Text(
              'partial',
              style: TextStyle(fontSize: 11, color: theme.colorScheme.outline),
            ),
        ],
      ),
    );
  }
}
