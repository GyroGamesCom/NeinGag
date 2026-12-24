import 'package:flutter/material.dart';

import 'package:neingag/models/models.dart';

/// Shows the comment action sheet and returns the chosen action string, or
/// `null` when the sheet is dismissed.
Future<String?> showCommentActionsSheet({
  required BuildContext context,
  required Comment comment,
  required bool canReport,
  required bool canBlock,
  required bool canCopyText,
  required bool canDelete,
  required bool canEdit,
  Future<bool>? followStatus,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    // The default height limit cuts the last actions off on small phones.
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (comment.user.hasProfile)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('View profile'),
                onTap: () => Navigator.pop(sheetContext, 'profile'),
              ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share comment'),
              onTap: () => Navigator.pop(sheetContext, 'share'),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Copy comment link'),
              onTap: () => Navigator.pop(sheetContext, 'copy-link'),
            ),
            ListTile(
              enabled: canCopyText,
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copy comment text'),
              onTap: canCopyText
                  ? () => Navigator.pop(sheetContext, 'copy-text')
                  : null,
            ),
            if (!comment.isDeleted && comment.hasMedia)
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('Download media'),
                onTap: () => Navigator.pop(sheetContext, 'download'),
              ),
            _FollowThreadTile(comment: comment, status: followStatus),
            if (canReport)
              ListTile(
                leading: const Icon(Icons.report_outlined),
                title: const Text('Report comment'),
                onTap: () => Navigator.pop(sheetContext, 'report'),
              ),
            if (canBlock)
              ListTile(
                leading: const Icon(Icons.block),
                title: const Text('Block user'),
                onTap: () => Navigator.pop(sheetContext, 'block'),
              ),
            if (canEdit)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit comment'),
                onTap: () => Navigator.pop(sheetContext, 'edit'),
              ),
            if (canDelete)
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
                title: Text(
                  'Delete comment',
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.error,
                  ),
                ),
                onTap: () => Navigator.pop(sheetContext, 'delete'),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Follow/unfollow row for the comment action sheet, showing a spinner while
/// the thread's current follow state is still being fetched.
class _FollowThreadTile extends StatelessWidget {
  const _FollowThreadTile({required this.comment, this.status});

  final Comment comment;
  final Future<bool>? status;

  @override
  Widget build(BuildContext context) {
    if (status == null) {
      final following = comment.followingThread;
      return ListTile(
        leading: Icon(
          following
              ? Icons.notifications_active_outlined
              : Icons.notifications_none,
        ),
        title: Text(following ? 'Unfollow thread' : 'Follow thread'),
        onTap: () => Navigator.pop(context, following ? 'unfollow' : 'follow'),
      );
    }
    return FutureBuilder<bool>(
      future: status,
      builder: (context, snapshot) {
        final following = snapshot.data ?? comment.followingThread;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        return ListTile(
          leading: Icon(
            following
                ? Icons.notifications_active_outlined
                : Icons.notifications_none,
          ),
          title: Text(following ? 'Unfollow thread' : 'Follow thread'),
          trailing: loading
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: loading
              ? null
              : () => Navigator.pop(context, following ? 'unfollow' : 'follow'),
        );
      },
    );
  }
}
