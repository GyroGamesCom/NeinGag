import 'post.dart';
import 'relative_time.dart';
import 'user.dart';

/// The `@name` at the very start of [text], without the trailing space.
///
/// 9GAG's reply action prepends one when a subcomment is answered, so the
/// mention is the only address information a flat reply carries. The handle
/// characters match the original app's `@[a-zA-Z0-9_]+` mention pattern.
String? leadingMentionToken(String text) {
  final match = _leadingMention.firstMatch(text);
  return match?.group(0)?.trim();
}

/// The handle inside [leadingMentionToken], without the `@`.
String leadingMentionHandle(String text) {
  final match = _leadingMention.firstMatch(text);
  return match?.group(1) ?? '';
}

final _leadingMention = RegExp(r'^\s*@([A-Za-z0-9_]+)');

class Comment {
  final String id;
  final String parent;
  final String text;
  final String mediaText;

  /// Preview image of a media comment (webp when available).
  final String mediaUrl;

  /// Large version used for the fullscreen viewer and pinch-zoom.
  final String mediaFullUrl;

  /// Animated GIF version of a media comment, when the API provides one.
  final String mediaAnimatedUrl;

  /// The original GIF file of an animated comment, when the API offers one.
  ///
  /// [mediaAnimatedUrl] prefers the smaller animated webp for playback, while
  /// downloads use the GIF so it keeps animating in every gallery app.
  final String mediaGifUrl;

  /// MP4 version of a video comment. GIF comments can also carry one, but the
  /// animated GIF remains the preferred source for those.
  final String mediaVideoUrl;

  /// Width / height of the comment media, used to lay the preview out before
  /// the image has downloaded.
  final double mediaAspectRatio;

  final String threadId;
  final String permalink;
  final String childrenUrl;
  final int level;
  int childrenTotal;
  final int timestamp;
  bool isDeleted;

  /// 0 = normal, 1 = 9GAG hides it, 2 = 9GAG shows it collapsed. Both non-zero
  /// values are comments the "Hide offensive comments" toggle should mask.
  final int offensiveLevel;

  /// Comment media/content marked sensitive by 9GAG.
  final bool isSensitive;

  final AppUser user;

  int likeCount;
  int dislikeCount;

  /// The signed-in user's vote on this comment: -1 down, 0 none, 1 up.
  /// The comment API does not return it, so it is restored from the local
  /// vote cache.
  int voteState;

  final List<Comment> replies = [];
  bool repliesLoaded = false;
  bool loadingReplies = false;

  /// Set once the last page of replies was fetched. 9GAG's [childrenTotal]
  /// also counts removed and hidden replies, so it can stay above the number
  /// of replies there are to load.
  bool repliesExhausted = false;

  /// Whether the reader folded this comment and everything below it into a
  /// single row. Descendants keep their own value, so opening it again brings
  /// the branch back the way it was.
  bool collapsed = false;

  /// Whether the user follows this comment's thread. Refreshed from
  /// `follow-thread` when the comment menu is opened.
  bool followingThread;

  /// Set when the reader taps a comment masked by "Hide offensive comments".
  bool offensiveRevealed = false;
  String? childrenNext;

  Comment({
    required this.id,
    required this.parent,
    required this.text,
    required this.mediaText,
    required this.mediaUrl,
    this.mediaFullUrl = '',
    this.mediaAnimatedUrl = '',
    this.mediaGifUrl = '',
    this.mediaVideoUrl = '',
    this.mediaAspectRatio = 0,
    required this.threadId,
    required this.permalink,
    required this.childrenUrl,
    required this.level,
    required this.childrenTotal,
    required this.likeCount,
    required this.dislikeCount,
    this.voteState = 0,
    this.followingThread = false,
    required this.timestamp,
    required this.isDeleted,
    this.offensiveLevel = 0,
    this.isSensitive = false,
    required this.user,
  });

  String get timeAgo => relativeTime(timestamp);

  /// Whether [me] wrote this comment. The comment API exposes both ids, and a
  /// post or comment can carry only one of them depending on the endpoint.
  bool isOwnedBy(AppUser? me) {
    if (me == null) return false;
    if (user.userId.isNotEmpty && user.userId == me.userId) return true;
    return user.accountId.isNotEmpty && user.accountId == me.accountId;
  }

  bool get hasMedia => mediaUrl.isNotEmpty || mediaVideoUrl.isNotEmpty;

  bool get hasVideo => mediaVideoUrl.isNotEmpty;

  /// The best attachment URL for saving this comment to the gallery.
  ///
  /// Animated comments keep their original GIF when the API offers one; the
  /// animated image, the MP4 and the largest still are the fallbacks, in that
  /// order. Returns an empty string when the comment has no media.
  String get downloadableMediaUrl {
    if (mediaGifUrl.isNotEmpty) return mediaGifUrl;
    if (mediaAnimatedUrl.isNotEmpty) return mediaAnimatedUrl;
    if (mediaVideoUrl.isNotEmpty) return mediaVideoUrl;
    if (mediaFullUrl.isNotEmpty) return mediaFullUrl;
    return mediaUrl;
  }

  /// Whether [downloadableMediaUrl] has to be saved through the video path.
  bool get downloadableMediaIsVideo =>
      mediaGifUrl.isEmpty &&
      mediaAnimatedUrl.isEmpty &&
      mediaVideoUrl.isNotEmpty;

  bool get isOffensive => offensiveLevel > 0;

  /// The comment id a reply to this comment belongs to.
  ///
  /// 9GAG keeps threads two levels deep. Replying to a subcomment joins the
  /// subcomment's top-level thread instead of nesting a third level, so the
  /// API receives the top-level comment as `parent`. The reply text also gets
  /// an `@name` mention so readers know who is being answered.
  String get replyParent => level > 1 && parent.isNotEmpty ? parent : id;

  /// The parent id a delete-and-repost edit uses.
  ///
  /// A top-level comment is reposted as another top-level comment (empty
  /// parent), while a reply keeps its original thread so it stays a reply.
  String get repostParent => level > 1 && parent.isNotEmpty ? parent : '';

  /// The text a reply to this comment starts with.
  ///
  /// A reply to a subcomment joins the same flat list as its siblings, so it
  /// gets an `@name` mention to say who is being answered, exactly like the
  /// original app. A reply to a top-level comment stays unchanged.
  String replyText(String text) {
    if (level <= 1) return text;
    final handle = user.handle.trim();
    if (handle.isEmpty) return text;
    final mention = '@$handle ';
    if (text.toLowerCase().startsWith(mention.toLowerCase())) return text;
    return '$mention$text';
  }

  /// The text an edit of this comment should post.
  ///
  /// Editing is a delete-and-repost, so a reply has to keep the leading
  /// `@name` that says whom it answers. Re-prefixing the author's own handle
  /// would change the addressee (and break the simulated nesting).
  String editText(String text) {
    if (level <= 1) return text;
    final mention = leadingMentionToken(this.text);
    if (mention == null || mention.isEmpty) return text;
    // If the edited text already starts with a mention, keep whatever the
    // author typed instead of prepending a second one.
    if (leadingMentionToken(text) != null) return text;
    return '$mention ${text.trimLeft()}';
  }

  /// Applies an optimistic comment vote and returns the previous state so the
  /// caller can roll back if the request fails.
  ///
  /// [score] is 1 (up), -1 (down) or 0 (clear); passing the current vote
  /// clears it, matching the app's vote toggle.
  ({int voteState, int likeCount, int dislikeCount}) applyVote(int score) {
    final previous = (
      voteState: voteState,
      likeCount: likeCount,
      dislikeCount: dislikeCount,
    );
    final next = voteState == score ? 0 : score;
    likeCount = likeCount - (voteState == 1 ? 1 : 0) + (next == 1 ? 1 : 0);
    dislikeCount =
        dislikeCount - (voteState == -1 ? 1 : 0) + (next == -1 ? 1 : 0);
    if (likeCount < 0) likeCount = 0;
    if (dislikeCount < 0) dislikeCount = 0;
    voteState = next;
    return previous;
  }

  static int _offensiveLevel(dynamic value) {
    if (value is bool) return value ? 1 : 0;
    if (value is num) return value.toInt();
    final text = value?.toString().trim();
    return int.tryParse(text ?? '') ?? 0;
  }

  static bool _flag(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value?.toString().trim().toLowerCase();
    return text == '1' || text == 'true';
  }

  factory Comment.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>();
    final media = _media(json);
    return Comment(
      id: json['commentId']?.toString() ?? '',
      parent: json['parent']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      mediaText: json['mediaText']?.toString() ?? '',
      mediaUrl: media.preview,
      mediaFullUrl: media.full,
      mediaAnimatedUrl: media.animated,
      mediaGifUrl: media.gif,
      mediaVideoUrl: media.video,
      mediaAspectRatio: media.aspectRatio,
      threadId: json['threadId']?.toString() ?? '',
      permalink: json['permalink']?.toString() ?? '',
      childrenUrl: json['childrenUrl']?.toString() ?? '',
      level: (json['level'] as num?)?.toInt() ?? 0,
      childrenTotal: (json['childrenTotal'] as num?)?.toInt() ?? 0,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      dislikeCount: (json['dislikeCount'] as num?)?.toInt() ?? 0,
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
      isDeleted: json['isDeleted'] == 1 || json['isDeleted'] == true,
      offensiveLevel: _offensiveLevel(json['isOffensive']),
      isSensitive: _flag(json['isSensitive']),
      user: AppUser.fromJson(user),
    );
  }

  /// Comment media is delivered in two shapes: newer responses put a
  /// `userMedia` attachment under `attachments`, while the comment list also
  /// embeds the same payload under `media` with an `imageMetaByType` wrapper.
  /// Both carry a still preview, sometimes an `imageXLarge` and, for GIF
  /// comments, animated/video variants.
  static _CommentMedia _media(Map<String, dynamic> json) {
    var found = const _CommentMedia();

    bool take(Map raw) {
      final wrapper = raw.cast<String, dynamic>();
      final data = wrapper['data'] is Map
          ? (wrapper['data'] as Map).cast<String, dynamic>()
          : wrapper;
      final meta = data['imageMetaByType'];
      final sourceMeta = data['sourceMeta'];
      final payload = meta is Map ? meta.cast<String, dynamic>() : data;
      final parsed = _mediaFrom(
        payload,
        fallbackRatio: sourceMeta is Map ? _imageRatio(sourceMeta) : null,
      );
      if (parsed.isEmpty) return false;
      found = parsed;
      return true;
    }

    final attachments = json['attachments'];
    if (attachments is List) {
      for (final item in attachments) {
        if (item is Map && item['data'] is Map) {
          if (take(item['data'] as Map)) break;
        }
      }
    }
    if (found.isEmpty) {
      final media = json['media'];
      if (media is List) {
        for (final item in media) {
          if (item is Map && take(item)) break;
        }
      } else if (media is Map) {
        take(media);
      }
    }
    return found;
  }

  static _CommentMedia _mediaFrom(
    Map<String, dynamic> data, {
    double? fallbackRatio,
  }) {
    final image = data['image'] is Map ? data['image'] as Map : null;
    final imageXLarge = data['imageXLarge'] is Map
        ? data['imageXLarge'] as Map
        : null;
    final animated = data['animated'] is Map ? data['animated'] as Map : null;
    final video = data['video'] is Map ? data['video'] as Map : null;

    final preview = _imageUrl(image);
    final large = _imageUrl(imageXLarge);
    // 9GAG also delivers GIF-style comment media as an `animated` MP4 (with
    // the same file also repeated under `video`). That is a video, not an
    // animated image, so it must never be handed to the image loader.
    final animatedUrl = _imageUrl(animated);
    final gifUrl = _gifUrl(animated);
    final videoUrl = _firstNonEmpty([
      _videoUrl(video),
      _animatedVideoUrl(animated),
    ]);
    final videoPoster = _posterUrl(video);
    final ratio =
        _imageRatio(image) ??
        _imageRatio(imageXLarge) ??
        _imageRatio(video) ??
        _imageRatio(animated) ??
        fallbackRatio ??
        0;

    return _CommentMedia(
      preview: preview.isNotEmpty
          ? preview
          : large.isNotEmpty
          ? large
          : animatedUrl.isNotEmpty
          ? animatedUrl
          : videoPoster,
      full: large.isNotEmpty ? large : preview,
      animated: animatedUrl,
      gif: gifUrl,
      video: videoUrl,
      aspectRatio: ratio,
    );
  }

  static String _imageUrl(Map? image) {
    if (image == null) return '';
    final webp = image['webpUrl'];
    if (webp is String && webp.isNotEmpty) return webp;
    final url = image['url'];
    if (url is! String || url.isEmpty || _looksLikeVideoUrl(url)) return '';
    return url;
  }

  /// The animated media's original GIF, ignoring webp and video variants.
  static String _gifUrl(Map? animated) {
    if (animated == null) return '';
    final url = animated['url'];
    if (url is! String || url.isEmpty) return '';
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return path.endsWith('.gif') ? url : '';
  }

  /// A video's still is exposed as `webpUrl`; its `url` is the MP4 itself and
  /// must not be handed to the image loader.
  static String _posterUrl(Map? media) {
    if (media == null) return '';
    final webp = media['webpUrl'];
    return webp is String ? webp : '';
  }

  static String _videoUrl(Map? video) {
    if (video == null) return '';
    final url = video['url'];
    return url is String ? url : '';
  }

  /// Older GIF-style comments carry the MP4 under `animated` without a
  /// separate `video` block. Only accept URLs that are clearly video files so
  /// an animated image is never treated as a video.
  static String _animatedVideoUrl(Map? animated) {
    if (animated == null) return '';
    final url = animated['url'];
    if (url is! String || url.isEmpty || !_looksLikeVideoUrl(url)) return '';
    return url;
  }

  static bool _looksLikeVideoUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return _videoExtensions.any(path.endsWith);
  }

  static const _videoExtensions = [
    '.mp4',
    '.m4v',
    '.mov',
    '.webm',
    '.3gp',
    '.m3u8',
    '.mpd',
  ];

  static String _firstNonEmpty(List<String> values) {
    for (final value in values) {
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  static double? _imageRatio(Map? image) {
    if (image == null) return null;
    final width = (image['width'] as num?)?.toDouble();
    final height = (image['height'] as num?)?.toDouble();
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    return width / height;
  }
}

class _CommentMedia {
  const _CommentMedia({
    this.preview = '',
    this.full = '',
    this.animated = '',
    this.gif = '',
    this.video = '',
    this.aspectRatio = 0,
  });

  final String preview;
  final String full;
  final String animated;
  final String gif;
  final String video;
  final double aspectRatio;

  bool get isEmpty =>
      preview.isEmpty &&
      full.isEmpty &&
      animated.isEmpty &&
      gif.isEmpty &&
      video.isEmpty;
}

/// A comment made by a profile owner, together with the post it belongs to.
class UserComment {
  const UserComment({required this.comment, required this.post});

  final Comment comment;
  final Post post;
}
