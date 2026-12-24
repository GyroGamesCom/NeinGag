import 'poll.dart';
import 'relative_time.dart';
import 'user.dart';

class Post {
  final Map<String, dynamic> raw;
  final String id;
  final String url;
  final String title;
  final String description;
  final String type;
  final int commentsCount;
  final int creationTs;
  final bool nsfw;
  final bool isAnonymous;
  final List<String> tags;
  final List<String> interests;
  final AppUser? creator;
  final String? imageUrl;
  final String? videoUrl;
  final String? posterUrl;
  final String feedId;

  /// Poll attached to this post, when the post is a poll.
  PostPoll? poll;

  int upVotes;
  int downVotes;
  int voteState; // -1 down, 0 none, 1 up

  Post({
    required this.raw,
    required this.id,
    required this.url,
    required this.title,
    required this.description,
    required this.type,
    required this.commentsCount,
    required this.creationTs,
    required this.nsfw,
    required this.isAnonymous,
    required this.tags,
    required this.interests,
    required this.creator,
    required this.imageUrl,
    required this.videoUrl,
    required this.posterUrl,
    required this.feedId,
    required this.upVotes,
    required this.downVotes,
    required this.voteState,
    this.poll,
  });

  /// Whether this post carries a poll. 9GAG keeps the post `type` as `Photo`
  /// for (image) polls, so the `polling` object is the reliable signal.
  bool get isPoll => poll != null;

  /// Updates the poll and mirrors it into [raw] so saving/caching the post
  /// keeps the latest results and vote state.
  void updatePoll(PostPoll value) {
    poll = value;
    raw['polling'] = value.toJson();
  }

  String get link {
    if (url.startsWith('http')) return url;
    return 'https://$url';
  }

  String get timeAgo => relativeTime(creationTs);

  /// Whether [me] created this post.
  bool isOwnedBy(AppUser? me) {
    final owner = creator;
    if (me == null || owner == null) return false;
    if (owner.userId.isNotEmpty && owner.userId == me.userId) return true;
    return owner.accountId.isNotEmpty && owner.accountId == me.accountId;
  }

  bool get hasVideo => videoUrl != null && videoUrl!.isNotEmpty;
  bool get hasImage => imageUrl != null && imageUrl!.isNotEmpty;

  /// Whether this post is a silent animated GIF rather than a video.
  ///
  /// 9GAG marks both GIFs and videos as `Animated` and delivers them as MP4
  /// variants under `images`. The `hasAudio` flag on those variants separates
  /// sound-bearing videos (1) from silent GIFs (0). A separate `video` object
  /// or `type: Video` is always treated as a video.
  bool get isGif {
    final kind = type.toLowerCase();
    if (kind == 'video') return false;
    final video = raw['video'];
    final hasSeparateVideo =
        video is Map &&
        [
          video['videoUrl'],
          video['hdUrl'],
          video['url'],
        ].any((url) => url is String && url.isNotEmpty);
    if (hasSeparateVideo) return false;
    final images = raw['images'];
    final hasAnimatedVariant =
        images is Map &&
        (images['image700sv'] != null || images['image460sv'] != null);
    if (kind != 'animated' && kind != 'gif' && !hasAnimatedVariant) {
      return false;
    }
    return !_animatedMediaHasAudio(images, video);
  }

  static bool _flagEnabled(Object? value) =>
      value == true || value == 1 || value == '1';

  static bool _animatedMediaHasAudio(Object? images, Object? video) {
    if (video is Map && _flagEnabled(video['hasAudio'])) return true;
    if (images is! Map) return false;
    for (final key in ['image700sv', 'image460sv']) {
      final variant = images[key];
      if (variant is Map && _flagEnabled(variant['hasAudio'])) return true;
    }
    return false;
  }

  /// Whether this post is a video (with or without sound), as opposed to a
  /// still image or silent GIF.
  bool get isVideo => hasVideo && !isGif;

  /// Whether the post belongs in the images-and-GIFs-only feed mode: a photo
  /// or silent GIF that is not a poll and has no video/audio media.
  bool get isImageOrGif => !isPoll && !isVideo && (hasImage || isGif);

  /// The image variant shown in feeds, which [imageUrl] is taken from.
  static Object? _feedImage(Map images) =>
      images['image700'] ?? images['image460'] ?? images['image460sa'];

  /// Width / height ratio of the picture behind [imageUrl], or null when its
  /// metadata is missing or cannot be right.
  double? get imageAspectRatio {
    final images = raw['images'];
    return images is Map ? _variantAspectRatio(_feedImage(images)) : null;
  }

  /// Width / height ratio from the video variant metadata, if available.
  double? get videoAspectRatio {
    final images = raw['images'];
    if (images is! Map) return null;
    return _variantAspectRatio(images['image700sv']) ??
        _variantAspectRatio(images['image460sv']);
  }

  /// Cards reserve space from these ratios before the media has loaded, so a
  /// bogus size must not leave a sliver or a screen-long hole in the feed.
  /// Real long posts reach roughly 1:20, hence the generous lower bound.
  static const _minAspectRatio = 0.04;
  static const _maxAspectRatio = 12.0;

  static double? _variantAspectRatio(Object? variant) {
    if (variant is! Map) return null;
    final width = variant['width'];
    final height = variant['height'];
    if (width is! num || height is! num || width <= 0 || height <= 0) {
      return null;
    }
    final ratio = width / height;
    return ratio < _minAspectRatio || ratio > _maxAspectRatio ? null : ratio;
  }

  factory Post.fromJson(Map<String, dynamic> json) {
    final images = (json['images'] as Map?)?.cast<String, dynamic>() ?? {};
    final videoObj = (json['video'] as Map?)?.cast<String, dynamic>();

    String? imageUrl;
    final image = _feedImage(images);
    if (image is Map) {
      imageUrl = image['webpUrl'] as String? ?? image['url'] as String?;
    }

    String? videoUrl;
    String? posterUrl;
    final animated = images['image700sv'] ?? images['image460sv'];
    if (animated is Map) {
      videoUrl = animated['url'] as String? ?? animated['h265Url'] as String?;
      posterUrl = imageUrl;
    }
    if (videoObj != null) {
      videoUrl ??=
          videoObj['videoUrl'] as String? ??
          videoObj['hdUrl'] as String? ??
          videoObj['url'] as String?;
      posterUrl ??=
          videoObj['poster'] as String? ?? videoObj['thumbnailUrl'] as String?;
    }

    final creatorJson = (json['creator'] as Map?)?.cast<String, dynamic>();

    final tags = <String>[];
    final rawTags = json['tags'];
    if (rawTags is List) {
      for (final t in rawTags) {
        if (t is Map && t['key'] is String) tags.add(t['key'] as String);
      }
    }

    final interests = <String>[];
    final rawInterests = json['interests'];
    if (rawInterests is List) {
      for (final interest in rawInterests) {
        if (interest is String && interest.isNotEmpty) interests.add(interest);
      }
    }

    final voted = json['isVoted']?.toString() ?? '0';
    int voteState = 0;
    if (voted == '1') voteState = 1;
    if (voted == '-1') voteState = -1;

    final id = json['id']?.toString() ?? '';
    final rawPoll = json['polling'] ?? json['poll'];
    final poll = rawPoll is Map
        ? PostPoll.fromJson(rawPoll.cast<String, dynamic>(), postId: id)
        : null;

    return Post(
      raw: json,
      id: id,
      url: json['url']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      type: json['type']?.toString() ?? 'Photo',
      commentsCount: (json['commentsCount'] as num?)?.toInt() ?? 0,
      creationTs: (json['creationTs'] as num?)?.toInt() ?? 0,
      nsfw: (json['nsfw'] as num?)?.toInt() == 1,
      isAnonymous: json['isAnonymous'] == true || json['isAnonymous'] == 1,
      tags: tags,
      interests: interests,
      creator: creatorJson == null ? null : AppUser.fromJson(creatorJson),
      imageUrl: imageUrl,
      videoUrl: videoUrl,
      posterUrl: posterUrl,
      feedId: json['feedId']?.toString() ?? '',
      upVotes: (json['upVoteCount'] as num?)?.toInt() ?? 0,
      downVotes: (json['downVoteCount'] as num?)?.toInt() ?? 0,
      voteState: voteState,
      poll: poll,
    );
  }

  Map<String, dynamic> toJson() => {
    ...raw,
    'isVoted': voteState,
    'upVoteCount': upVotes,
    'downVoteCount': downVotes,
  };
}
