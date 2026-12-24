import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/image_cache.dart';
import '../models/models.dart';

/// Shares a still post image between a feed card and the post viewer so it
/// expands into place and collapses back into the feed, similar to opening a
/// post in Reddit.
///
/// Videos deliberately keep their existing route hand-off instead: the feed
/// and viewer surfaces share one live player controller, and a Hero flight
/// would unmount both surfaces for the duration of the flight.
class PostMediaHero extends StatelessWidget {
  const PostMediaHero({
    super.key,
    required this.tag,
    required this.post,
    required this.child,
  });

  final Object tag;
  final Post post;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: tag,
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      flightShuttleBuilder: (_, __, ___, ____, _____) =>
          PostMediaHeroShuttle(post: post),
      child: child,
    );
  }
}

/// The lightweight copy of the post image that flies between routes.
///
/// It paints nothing but the cached image: the viewer's black background fades
/// with its route, and the feed and viewer keep their own widgets untouched.
class PostMediaHeroShuttle extends StatelessWidget {
  const PostMediaHeroShuttle({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final image = post.imageUrl;
    if (image == null || image.isEmpty) return const SizedBox.expand();
    return CachedNetworkImage(
      cacheManager: AppImageCache.manager,
      imageUrl: image,
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.contain,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (_, __) => const SizedBox.expand(),
      errorWidget: (_, __, ___) => const SizedBox.expand(),
    );
  }
}
