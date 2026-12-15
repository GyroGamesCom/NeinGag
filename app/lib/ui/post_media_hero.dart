import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/image_cache.dart';
import '../models/models.dart';

/// Shares a still post image between a feed card and the fullscreen post
/// viewer so it expands into place and collapses back into the feed, similar
/// to opening a post in Reddit.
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
      flightShuttleBuilder:
          (flightContext, animation, direction, fromContext, toContext) {
            return PostMediaHeroShuttle(
              post: post,
              animation: animation,
              direction: direction,
            );
          },
      child: child,
    );
  }
}

/// The lightweight copy of the post image that flies between routes.
///
/// It only paints the cached image against a fading black backdrop, so the
/// feed and viewer keep their own widgets (and video controllers) untouched.
class PostMediaHeroShuttle extends StatelessWidget {
  const PostMediaHeroShuttle({
    super.key,
    required this.post,
    required this.animation,
    required this.direction,
  });

  final Post post;
  final Animation<double> animation;
  final HeroFlightDirection direction;

  @override
  Widget build(BuildContext context) {
    // For pushes the flight runs feed -> viewer; for pops it runs
    // viewer -> feed. Normalize both to 0 = feed card, 1 = viewer.
    final raw = animation.value.clamp(0.0, 1.0);
    final progress = direction == HeroFlightDirection.pop ? 1 - raw : raw;
    final backdrop = Curves.easeOut.transform(progress);
    final image = post.imageUrl;
    return ColoredBox(
      color: Colors.black.withValues(alpha: backdrop),
      child: image == null || image.isEmpty
          ? const SizedBox.expand()
          : CachedNetworkImage(
              cacheManager: AppImageCache.manager,
              imageUrl: image,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain,
              fadeInDuration: Duration.zero,
              fadeOutDuration: Duration.zero,
              placeholder: (_, __) => const SizedBox.expand(),
              errorWidget: (_, __, ___) => const SizedBox.expand(),
            ),
    );
  }
}
