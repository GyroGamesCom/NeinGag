import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/image_cache.dart';
import '../../models/models.dart';
import '../comment_media_page.dart';
import '../widgets.dart';

/// A comment the user left on a post, shown with a preview of that post.
class CommentHistoryCard extends StatelessWidget {
  const CommentHistoryCard({
    super.key,
    required this.item,
    required this.onTap,
  });

  final UserComment item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final comment = item.comment;
    final post = item.post;
    final text = comment.text.isNotEmpty ? comment.text : comment.mediaText;

    return Card(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppAvatar(user: comment.user, radius: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      comment.user.handle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    comment.timeAgo,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (text.isNotEmpty)
                LinkText(
                  text,
                  style: const TextStyle(fontSize: 14, height: 1.3),
                )
              else if (!comment.hasMedia)
                const LinkText(
                  '[media comment]',
                  style: TextStyle(fontSize: 14, height: 1.3),
                ),
              if (comment.hasMedia)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openCommentMedia(context, comment),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        height: 170,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (comment.mediaUrl.isNotEmpty)
                              CachedNetworkImage(
                                cacheManager: AppImageCache.manager,
                                imageUrl: comment.mediaUrl,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => ColoredBox(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                ),
                                errorWidget: (_, __, ___) => ColoredBox(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              )
                            else
                              const ColoredBox(color: Colors.black),
                            if (comment.hasVideo &&
                                comment.mediaAnimatedUrl.isEmpty)
                              const Center(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Icon(
                                      Icons.play_arrow,
                                      color: Colors.white,
                                      size: 32,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.thumb_up_alt_outlined,
                    size: 13,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${comment.likeCount}',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.thumb_down_alt_outlined,
                    size: 13,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${comment.dislikeCount}',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  if (comment.level > 1) ...[
                    const SizedBox(width: 10),
                    Text(
                      'Reply',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    'View post',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 15,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    PostThumb(post: post),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.title.isEmpty ? 'Post ${post.id}' : post.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            post.creator == null
                                ? 'Anonymous'
                                : 'by @${post.creator!.handle}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small square thumbnail of a post's image, with an icon fallback.
class PostThumb extends StatelessWidget {
  const PostThumb({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = post.imageUrl;
    if (url == null || url.isEmpty) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          Icons.article_outlined,
          size: 20,
          color: theme.colorScheme.outline,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: CachedNetworkImage(
        cacheManager: AppImageCache.manager,
        imageUrl: url,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(
          width: 44,
          height: 44,
          color: theme.colorScheme.surfaceContainerHighest,
        ),
        errorWidget: (_, __, ___) => Container(
          width: 44,
          height: 44,
          color: theme.colorScheme.surfaceContainerHighest,
          child: Icon(
            Icons.broken_image_outlined,
            size: 18,
            color: theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}
