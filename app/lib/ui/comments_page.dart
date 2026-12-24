import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../core/api/api_exception.dart';
import '../core/log.dart';
import '../core/media_download.dart';
import '../core/settings.dart';
import '../models/api_models.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'comments/collapse_all_bar.dart';
import 'comments/comment_actions_sheet.dart';
import 'comments/comment_composer.dart';
import 'comments/comment_highlight.dart';
import 'comments/comment_list_scroll.dart';
import 'comments/comment_thread.dart';
import 'comments/edit_comment_dialog.dart';
import 'comments/thread_controls.dart';
import 'profile/profile_page.dart';
import 'widgets.dart';

class CommentsPage extends StatefulWidget {
  const CommentsPage({
    super.key,
    required this.post,
    this.embedded = false,
    this.focusCommentId,
    this.onInteract,
    this.header,
  });

  final Post post;

  /// Optional content shown at the top of the comment list, such as the poll
  /// attached to the post.
  final Widget? header;

  /// When true the comment thread is rendered without its own Scaffold/AppBar,
  /// so it can sit underneath a playing video or image.
  final bool embedded;

  /// A comment to reveal once the list loads. Used when a notification points
  /// at a specific comment (including replies that are not on the first page).
  final String? focusCommentId;

  /// Called when the user touches or scrolls the comment area.
  final VoidCallback? onInteract;

  @override
  State<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends State<CommentsPage> {
  /// Comment videos are limited by the comment media service.
  static const _maxVideoDuration = Duration(minutes: 2);

  /// Report codes used by 9GAG's comment moderation endpoint. They are not
  /// sequential; each value mirrors the original app's report-type mapping.
  static const _reportReasons = <({String label, int code})>[
    (label: 'Spam', code: 2),
    (label: 'Pornography', code: 3),
    (label: 'Hatred and bullying', code: 5),
    (label: 'Self-harm', code: 6),
    (label: 'Violent, gory or harmful content', code: 7),
    (label: 'Child porn', code: 8),
    (label: 'Illegal activities', code: 9),
    (label: 'Impersonation', code: 11),
  ];

  /// How close to the end of the list the next page of comments is fetched.
  static const _autoLoadExtent = 600.0;

  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _anchorKey = GlobalKey();
  final _trees = CommentTreeCache();

  /// The latest folding or unfolding to animate, or null when the last change
  /// has to show up at once.
  CollapseMotion? _motion;
  CommentHighlight? _highlight;

  /// The thread the reader is inside of while its top-level comment is
  /// scrolled out of view.
  final _currentThread = ValueNotifier<Comment?>(null);
  bool _threadUpdateScheduled = false;

  /// Identifies the running search in [_scrollToComment], so a newer one stops
  /// it.
  int _scrollSearch = 0;
  double _viewportHeight = 0;

  /// Comment opened from a notification, scrolled to once it is loaded.
  String? _focusId;
  bool _focusRevealed = false;
  bool _focusLoading = false;
  bool _focusAnchorAttempted = false;

  List<Comment> _comments = [];
  Map<String, int> _commentVotes = {};

  /// Exact reply targets recorded for comments posted in this session. 9GAG's
  /// flat threads only keep an `@name`, which is ambiguous when that user has
  /// written several comments; this map restores the clicked parent for the
  /// author's own replies until the page is reopened.
  final Map<String, String> _replyTargets = {};
  bool _loading = true;
  String? _error;
  String _replyTo = '';
  String _replyToName = '';
  String? _next;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;

  /// Whether reaching the end of the list may fetch the next page by itself.
  /// Off after an error or a page without anything new, so the reader decides
  /// when to try again.
  bool _autoLoad = true;

  final _picker = ImagePicker();
  CommentAttachment? _attachment;

  /// True from the attach tap until the picked file is ready. On iOS the
  /// plugin keeps the request open after the picker closes while it copies the
  /// file (GIFs, videos and iCloud items can take seconds); a second pick in
  /// that window cancels the first with a `multiple_request` error.
  bool _pickingAttachment = false;
  bool _sending = false;
  bool _uploadingAttachment = false;

  @override
  void initState() {
    super.initState();
    final focus = widget.focusCommentId?.trim() ?? '';
    _focusId = focus.isEmpty ? null : focus;
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    _currentThread.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      var votes = <String, int>{};
      try {
        votes = await app.db.commentVotes();
      } catch (e) {
        logError('Failed to read cached comment votes: $e');
      }
      final page = await app.api.comments(widget.post);
      if (mounted) {
        setState(() {
          _commentVotes = votes;
          _comments = page.comments;
          for (final comment in _comments) {
            _applyVote(comment);
          }
          _next = _usableCursor(page.next);
          _loadMoreFailed = false;
          _autoLoad = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        unawaited(_revealFocusedComment());
      }
    }
  }

  /// Restores the user's cached vote on a freshly fetched comment tree.
  void _applyVote(Comment comment) {
    final cached = _commentVotes[comment.id];
    if (cached != null) comment.voteState = cached;
    for (final reply in comment.replies) {
      _applyVote(reply);
    }
  }

  Future<void> _loadReplies(Comment comment, {bool more = false}) async {
    if (comment.loadingReplies) return;
    final cursor = more ? comment.childrenNext : null;
    if ((cursor == null || cursor.isEmpty) && comment.childrenUrl.isEmpty) {
      // A comment without a children URL has nothing to page through. Its
      // known replies (for example a just-posted one) are already listed.
      if (!comment.repliesLoaded) {
        setState(() => comment.repliesLoaded = true);
      }
      return;
    }
    setState(() => comment.loadingReplies = true);
    try {
      final page = await context.read<AppState>().api.replies(
        comment,
        cursor: cursor,
      );
      if (!mounted) return;
      // Replies are sorted under the comment they answer, which can be above
      // what is on screen by now.
      _holdReadingPosition(
        preferred: more ? _lastShownReply(_treeOf(comment)).comment : null,
      );
      setState(() {
        if (!more) comment.replies.clear();
        final known = comment.replies.map((reply) => reply.id).toSet();
        for (final reply in page.comments) {
          _applyVote(reply);
          // A freshly posted reply may also be part of the fetched page.
          if (known.add(reply.id)) comment.replies.add(reply);
        }
        comment.repliesLoaded = true;
        comment.childrenNext = page.next;
        comment.repliesExhausted = page.next?.isEmpty ?? true;
        comment.loadingReplies = false;
      });
      unawaited(_revealFocusedComment());
    } catch (e) {
      if (!mounted) return;
      setState(() => comment.loadingReplies = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not load replies: $e')));
    }
  }

  /// Handles a tap on a comment. Like on 9GAG, the first tap on a top-level
  /// comment fetches its replies; every other tap folds or opens the comment.
  void _toggleComment(CommentTreeNode node) {
    final comment = node.comment;
    if (node.awaitsReplies && !comment.collapsed) {
      _loadReplies(comment);
      return;
    }
    _setCollapsed(comment, !comment.collapsed);
  }

  /// Folds or opens [comment] without the reader losing their place.
  ///
  /// Nothing above the comment changes, so its row stays where it is as long
  /// as its top edge is on screen. When it is not, the list would be left
  /// somewhere in the content that follows. The row's offset is still valid
  /// after the change, so the list moves there within the same frame.
  void _setCollapsed(Comment comment, bool collapsed) {
    final row = commentRowBox(comment);
    final top = row == null ? null : revealOffsetOf(row);
    final land = collapsed && top != null && top < _scroll.offset - 0.5;
    setState(() {
      comment.collapsed = collapsed;
      _motion = land || MediaQuery.disableAnimationsOf(context)
          ? null
          : CollapseMotion({comment});
      if (land) _highlight = CommentHighlight.landing(comment);
    });
    if (land) _scroll.jumpTo(top);
  }

  bool get _allCollapsed => _comments.every((comment) => comment.collapsed);

  /// Folds or opens every top-level comment. Replies that were never loaded
  /// stay unloaded.
  void _setAllCollapsed(bool collapsed) {
    final changed = {
      for (final comment in _comments)
        if (comment.collapsed != collapsed) comment,
    };
    setState(() {
      for (final comment in changed) {
        comment.collapsed = collapsed;
      }
      _motion = MediaQuery.disableAnimationsOf(context)
          ? null
          : CollapseMotion(changed);
    });
  }

  /// A cursor that leads to another page, or null. An empty or repeated one
  /// would fetch the same comments over and over.
  String? _usableCursor(String? next, {String? current}) =>
      next == null || next.isEmpty || next == current ? null : next;

  void _onScroll() {
    _scheduleThreadUpdate();
    if (_autoLoad && _scroll.position.extentAfter < _autoLoadExtent) {
      _loadMoreComments();
    }
  }

  Future<void> _loadMoreComments() async {
    final cursor = _next;
    if (cursor == null || _loadingMore) return;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      final page = await context.read<AppState>().api.comments(
        widget.post,
        cursor: cursor,
      );
      if (!mounted) return;
      setState(() {
        final keepCollapsed = _allCollapsed;
        final known = _comments.map((comment) => comment.id).toSet();
        // Comments move between pages while people vote, so a page can repeat
        // some that are listed already.
        final added = [
          for (final comment in page.comments)
            if (comment.id.isEmpty || known.add(comment.id)) comment,
        ];
        for (final comment in added) {
          _applyVote(comment);
          comment.collapsed = keepCollapsed;
        }
        _comments.addAll(added);
        _next = _usableCursor(page.next, current: cursor);
        _autoLoad = added.isNotEmpty;
        _loadingMore = false;
      });
      unawaited(_revealFocusedComment());
    } catch (e) {
      logError('Failed to load more comments: $e');
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _loadMoreFailed = true;
        _autoLoad = false;
      });
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    final text = _controller.text.trim();
    final attachment = _attachment;
    if (text.isEmpty && attachment == null) return;
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      _showMessage('Log in to comment');
      return;
    }
    final replyToId = _replyTo;
    final replyTarget = replyToId.isEmpty
        ? null
        : _findComment(_comments, replyToId);
    final parentId = replyTarget?.replyParent ?? replyToId;
    final replyText = replyTarget?.replyText(text) ?? text;
    final follow = app.settings.followThreadOnReply;
    // Sending is a single action: close the keyboard right away instead of
    // leaving the composer focused while the request and list update finish.
    _focus.unfocus();
    setState(() {
      _sending = true;
      _uploadingAttachment = attachment != null && attachment.upload == null;
    });
    try {
      CommentMediaUpload? media = attachment?.upload;
      if (attachment != null && media == null) {
        media = await app.api.uploadCommentMedia(
          file: File(attachment.file.path),
        );
        // Keep the upload so a failed comment post can be retried without
        // sending the same file again.
        attachment.upload = media;
        if (mounted) setState(() => _uploadingAttachment = false);
      }
      final posted = await app.api.addComment(
        widget.post,
        replyText,
        parent: parentId,
        follow: follow,
        media: media,
      );
      if (!mounted) return;
      _controller.clear();
      final parent = parentId.isEmpty
          ? null
          : _findComment(_comments, parentId);
      final wasLoaded = parent?.repliesLoaded ?? false;
      setState(() {
        if (_replyTo == replyToId) {
          _replyTo = '';
          _replyToName = '';
        }
        _attachment = null;
        if (posted == null) return;
        if (posted.id.isNotEmpty && replyToId.isNotEmpty) {
          _replyTargets[posted.id] = replyToId;
        }
        if (parentId.isEmpty) {
          // A new top-level comment goes on top, like in the original app.
          _comments.insert(0, posted);
        } else if (parent != null) {
          final known = parent.replies.any((reply) => reply.id == posted.id);
          if (!known) {
            // A subcomment's reply is a sibling in the same top-level thread,
            // so it always lands in the parent's reply list.
            parent.replies.add(posted);
            parent.childrenTotal += 1;
          }
          parent.repliesLoaded = true;
        }
      });
      if (parentId.isNotEmpty && follow) {
        _markThreadFollowing(parentId);
      }
      if (parent != null &&
          !wasLoaded &&
          !parent.loadingReplies &&
          parent.childrenUrl.isNotEmpty &&
          parent.replies.length < parent.childrenTotal) {
        // Fill in the other replies that were not loaded before. A comment
        // without a children URL keeps the reply we already have.
        await _loadReplies(parent);
        // The fetched page may not contain a brand-new reply when the thread
        // is sorted by hot; keep it visible for the author.
        if (posted != null &&
            mounted &&
            !parent.replies.any((reply) => reply.id == posted.id)) {
          setState(() => parent.replies.insert(0, posted));
        }
      }
      if (posted != null) {
        if (media != null && !posted.hasMedia) {
          await _refreshPostedMedia(posted, isReply: parentId.isNotEmpty);
        }
        _revealPostedComment(posted);
      } else {
        await _refreshComments();
      }
    } catch (e) {
      if (mounted) _showMessage(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _uploadingAttachment = false;
        });
      }
    }
  }

  Future<void> _pickAttachment() async {
    if (_sending || _pickingAttachment) return;
    if (!context.read<AppState>().isLoggedIn) {
      _showMessage('Log in to attach media');
      return;
    }
    setState(() => _pickingAttachment = true);
    try {
      await _chooseAndPickAttachment();
    } finally {
      if (mounted) setState(() => _pickingAttachment = false);
    }
  }

  Future<void> _chooseAndPickAttachment() async {
    final choice = await showModalBottomSheet<_AttachmentChoice>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose a photo or GIF'),
              subtitle: const Text('From your gallery'),
              onTap: () =>
                  Navigator.pop(sheetContext, _AttachmentChoice.imageGallery),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('Choose a video'),
              subtitle: const Text('Up to 2 minutes'),
              onTap: () =>
                  Navigator.pop(sheetContext, _AttachmentChoice.videoGallery),
            ),
            if (Platform.isAndroid || Platform.isIOS) ...[
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                onTap: () =>
                    Navigator.pop(sheetContext, _AttachmentChoice.imageCamera),
              ),
              ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: const Text('Record a video'),
                subtitle: const Text('Up to 2 minutes'),
                onTap: () =>
                    Navigator.pop(sheetContext, _AttachmentChoice.videoCamera),
              ),
            ],
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    // The sheet is still animating away; presenting the platform picker now
    // can leave it unresponsive (see [waitForModalSheetDismissal]).
    await waitForModalSheetDismissal();
    if (!mounted) return;
    final video =
        choice == _AttachmentChoice.videoGallery ||
        choice == _AttachmentChoice.videoCamera;
    final source = switch (choice) {
      _AttachmentChoice.imageGallery ||
      _AttachmentChoice.videoGallery => ImageSource.gallery,
      _AttachmentChoice.imageCamera ||
      _AttachmentChoice.videoCamera => ImageSource.camera,
    };
    try {
      final picked = video
          ? await _picker.pickVideo(
              source: source,
              maxDuration: _maxVideoDuration,
            )
          : await _picker.pickImage(source: source);
      if (picked == null) return;
      final file = File(picked.path);
      final size = await file.length();
      final ext = p.extension(picked.path).toLowerCase();
      final animated = ext == '.gif';
      final limit = video
          ? 100 * 1024 * 1024
          : animated
          ? 5 * 1024 * 1024
          : 10 * 1024 * 1024;
      if (size > limit) {
        _showMessage(
          video
              ? 'This video is larger than 100 MB. Try a shorter video.'
              : animated
              ? 'This GIF is larger than 5 MB. Try a smaller file.'
              : 'This image is larger than 10 MB. Try a smaller file.',
        );
        return;
      }
      if (video) {
        final duration = await _readVideoDuration(file);
        if (duration != null && duration > _maxVideoDuration) {
          _showMessage('Videos can be at most 2 minutes long.');
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _attachment = CommentAttachment(
          file: picked,
          sizeBytes: size,
          isVideo: video,
        );
      });
    } on PlatformException catch (error) {
      // A superseded request is not a failure the user needs to hear about.
      if (error.code == 'multiple_request') return;
      _showMessage('Could not open the picker: ${error.message ?? error.code}');
    } catch (error) {
      _showMessage('Could not open the picker: $error');
    }
  }

  /// Reads a picked video's duration so a long gallery clip is rejected before
  /// it is uploaded. An unreadable file is left to the server to judge.
  Future<Duration?> _readVideoDuration(File file) async {
    final controller = VideoPlayerController.file(file);
    try {
      await controller.initialize();
      return controller.value.duration;
    } catch (e) {
      logError('Failed to inspect comment video: $e');
      return null;
    } finally {
      await controller.dispose();
    }
  }

  void _clearAttachment() {
    if (_sending) return;
    setState(() => _attachment = null);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Brings the just-posted comment into view, so a reply does not leave the
  /// reader looking at their old scroll position.
  void _revealPostedComment(Comment posted) {
    if (!mounted) return;
    // A reload in between may have replaced it with the server's copy.
    final shown = posted.id.isEmpty ? null : _findComment(_comments, posted.id);
    _revealComment(shown ?? posted);
  }

  /// Fetches the picture of a just-posted media comment. It can be missing
  /// from the create response, while the comment list always carries it.
  Future<void> _refreshPostedMedia(
    Comment posted, {
    required bool isReply,
  }) async {
    if (!isReply) {
      await _refreshComments();
      return;
    }
    // Reloading the whole list would close the thread that was just answered,
    // so only the reply itself is replaced.
    try {
      final page = await context.read<AppState>().api.anchoredComments(
        widget.post,
        posted.id,
        level: 2,
      );
      final fresh = _findComment(page.comments, posted.id);
      if (!mounted || fresh == null) return;
      setState(() => _replaceCommentInTree(_comments, posted.id, fresh));
    } catch (e) {
      logError('Failed to load the posted comment media: $e');
    }
  }

  /// Reloads the list without replacing it with a spinner. Used only when the
  /// add-comment response did not include the created comment; the current
  /// scroll offset is kept so the reader stays where they were.
  Future<void> _refreshComments() async {
    final offset = _scroll.hasClients ? _scroll.offset : null;
    try {
      final page = await context.read<AppState>().api.comments(widget.post);
      if (!mounted) return;
      setState(() {
        _comments = page.comments;
        for (final comment in _comments) {
          _applyVote(comment);
        }
        _next = _usableCursor(page.next);
        _loadMoreFailed = false;
        _autoLoad = true;
      });
      if (offset != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll.hasClients) return;
          _scroll.jumpTo(
            offset.clamp(0.0, _scroll.position.maxScrollExtent).toDouble(),
          );
        });
      }
    } catch (e) {
      // The comment itself was posted; keep whatever is already on screen.
      logError('Failed to restore scroll position: $e');
    }
  }

  /// Finds a comment in the loaded tree by id.
  Comment? _findComment(List<Comment> comments, String id) {
    for (final comment in comments) {
      if (comment.id == id) return comment;
      final found = _findComment(comment.replies, id);
      if (found != null) return found;
    }
    return null;
  }

  /// Whether [comment] has replies in the rendered thread.
  ///
  /// Flat server data only lists direct replies. With simulated nesting a
  /// level-2 comment can own a whole sub-thread without having any server
  /// children, and editing or deleting it must keep that conversation
  /// attached instead of treating it as a leaf.
  bool _hasReplies(Comment comment) {
    if (comment.childrenTotal > 0 || comment.replies.isNotEmpty) return true;
    final node = _displayNode(comment);
    return node != null && node.totalReplies > 0;
  }

  /// The top-level comment whose flat reply list contains [comment].
  Comment? _topLevelThreadOf(Comment comment) {
    for (final top in _comments) {
      if (identical(top, comment) ||
          _findComment(top.replies, comment.id) != null) {
        return top;
      }
    }
    return null;
  }

  /// The rendered tree of the top-level comment [root].
  CommentTreeNode _treeOf(Comment root) => _trees.treeFor(
    root,
    nestSubReplies: context.read<AppState>().settings.nestSubReplies,
    replyTargets: _replyTargets,
  );

  /// Finds [comment]'s row in its rendered thread.
  CommentTreeNode? _displayNode(Comment comment) {
    final root = _topLevelThreadOf(comment);
    return root == null ? null : _treeOf(root).find(comment);
  }

  /// The row a thread currently ends with.
  CommentTreeNode _lastShownReply(CommentTreeNode node) {
    var last = node;
    while (!last.comment.collapsed && last.replies.isNotEmpty) {
      last = last.replies.last;
    }
    return last;
  }

  /// Keeps what the reader is looking at in place while rows around it change.
  ///
  /// Holds on to [preferred] when it is on screen and otherwise to the comment
  /// a quarter down the list, roughly where people read.
  void _holdReadingPosition({Comment? preferred}) {
    final sliver = _anchorKey.currentContext?.findRenderObject();
    if (sliver is! RenderSliverScrollAnchor || !_scroll.hasClients) return;
    final top = _scroll.offset;
    final height = _scroll.position.viewportDimension;
    final target = preferred == null ? null : commentRowBox(preferred);
    if (target != null) {
      final offset = revealOffsetOf(target);
      if (offset >= top && offset < top + height) {
        sliver.hold(target);
        return;
      }
    }
    RenderBox? held;
    var heldOffset = double.negativeInfinity;
    for (final thread in _comments) {
      if (commentThreadBox(thread) == null) continue;
      for (final comment in [thread, ...thread.replies]) {
        final row = commentRowBox(comment);
        if (row == null) continue;
        final offset = revealOffsetOf(row);
        if (offset > heldOffset && offset <= top + height / 4) {
          held = row;
          heldOffset = offset;
        }
      }
    }
    if (held != null) sliver.hold(held);
  }

  /// Finds out which thread the reader is in once the current frame is laid
  /// out.
  void _scheduleThreadUpdate() {
    if (_threadUpdateScheduled) return;
    _threadUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _threadUpdateScheduled = false;
      if (mounted) _currentThread.value = _threadBeingRead();
    });
  }

  /// The thread at the top of the list, if its top-level comment is out of
  /// view and there is still a good part of it left to read. Without the
  /// second condition the controls would blink on every short thread.
  Comment? _threadBeingRead() {
    if (!_scroll.hasClients) return null;
    final top = _scroll.offset;
    for (final comment in _comments) {
      final thread = commentThreadBox(comment);
      if (thread == null) continue;
      final start = revealOffsetOf(thread);
      final end = start + thread.size.height;
      if (end <= top) continue;
      final root = commentRowBox(comment);
      if (start >= top || root == null) return null;
      final hidden = revealOffsetOf(root) + root.size.height <= top;
      final left = end - top;
      return hidden && left > _scroll.position.viewportDimension * 0.4
          ? comment
          : null;
    }
    return null;
  }

  void _collapseCurrentThread() {
    final comment = _currentThread.value;
    if (comment != null) _setCollapsed(comment, true);
  }

  void _scrollToNextThread() {
    final comment = _currentThread.value;
    final thread = comment == null ? null : commentThreadBox(comment);
    if (thread == null) return;
    // The next thread starts where this one ends, built already or not.
    _scrollTo(revealOffsetOf(thread) + thread.size.height);
  }

  void _scrollToPreviousThread() {
    final comment = _currentThread.value;
    if (comment == null) return;
    final index = _comments.indexOf(comment);
    _scrollToComment(index > 0 ? _comments[index - 1] : comment, alignment: 0);
  }

  void _scrollTo(double offset) {
    final position = _scroll.position;
    final target = offset
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
      return;
    }
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// Scrolls [comment]'s row to [alignment] in the list, where 0 is the top.
  ///
  /// Threads are built lazily, so a row further away has no position yet. The
  /// list then jumps towards it until it does, which takes a frame or two.
  void _scrollToComment(
    Comment comment, {
    double alignment = 0.25,
    VoidCallback? onReached,
  }) {
    final search = ++_scrollSearch;
    void step(int attempt) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || search != _scrollSearch || !_scroll.hasClients) return;
        final position = _scroll.position;
        final row = commentRowBox(comment);
        if (row != null) {
          // Never push the start of a comment taller than the list out of it.
          final room = math.max(
            0.0,
            position.viewportDimension - row.size.height,
          );
          _scrollTo(revealOffsetOf(row) - room * alignment);
          onReached?.call();
          return;
        }
        final next = attempt < 40 ? _offsetTowards(comment) : null;
        if (next == null || (next - position.pixels).abs() < 1) return;
        _scroll.jumpTo(next);
        step(attempt + 1);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }

    step(0);
  }

  /// A scroll offset closer to [comment], whose thread is not built right now.
  /// Null when it is not listed.
  double? _offsetTowards(Comment comment) {
    final thread = _topLevelThreadOf(comment);
    final target = thread == null ? -1 : _comments.indexOf(thread);
    if (target < 0) return null;
    final first = _comments.indexWhere((c) => commentThreadBox(c) != null);
    final last = _comments.lastIndexWhere((c) => commentThreadBox(c) != null);
    final position = _scroll.position;
    // Aiming half a screen past the edge of the built threads is certain to
    // build the neighbouring one; the ones beyond it are estimated.
    final overlap = position.viewportDimension / 2;
    final average = position.maxScrollExtent / _comments.length;
    final double offset;
    if (first < 0) {
      // Only a tall header is on screen so far.
      offset = position.pixels + position.viewportDimension;
    } else if (target < first) {
      offset =
          revealOffsetOf(commentThreadBox(_comments[first])!) -
          overlap -
          (first - target - 1) * average;
    } else if (target > last) {
      final box = commentThreadBox(_comments[last])!;
      offset =
          revealOffsetOf(box) +
          box.size.height -
          overlap +
          (target - last - 1) * average;
    } else {
      return null;
    }
    return offset
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
  }

  /// Opens everything [comment] is folded into and scrolls to it.
  void _revealComment(Comment comment) {
    final thread = _topLevelThreadOf(comment);
    if (thread == null) return;
    setState(() {
      // The rows have to reach their final size at once to be measured.
      _motion = null;
      if (!identical(thread, comment)) thread.repliesLoaded = true;
      var node = _treeOf(thread).find(comment);
      while (node != null) {
        node.comment.collapsed = false;
        node = node.parent;
      }
    });
    _scrollToComment(
      comment,
      onReached: () =>
          setState(() => _highlight = CommentHighlight.reveal(comment)),
    );
  }

  /// Reveals the comment a notification pointed at.
  ///
  /// The target is usually already in the loaded tree (a first-page or
  /// explicitly expanded comment). When it is not — a reply deeper in a thread
  /// or a comment beyond the first page — the comment service's `anchor` mode
  /// loads the exact page that contains it, which is how the original app
  /// follows notification and `#cs_comment_id` links.
  Future<void> _revealFocusedComment() async {
    final id = _focusId;
    if (id == null || _focusRevealed || !mounted) return;

    final loaded = _findComment(_comments, id);
    if (loaded != null) {
      _openNotifiedComment(loaded);
      return;
    }
    if (_focusLoading || _focusAnchorAttempted) return;
    _focusAnchorAttempted = true;
    _focusLoading = true;
    try {
      final app = context.read<AppState>();
      var page = await app.api.anchoredComments(widget.post, id, level: 2);
      var target = _findComment(page.comments, id);
      if (target == null) {
        page = await app.api.anchoredComments(widget.post, id, level: 1);
        target = _findComment(page.comments, id);
      }
      if (!mounted || target == null) return;

      CommentPage? parentPage;
      if (target.level > 1 && target.parent.isNotEmpty) {
        if (_findComment(_comments, target.parent) == null) {
          parentPage = await app.api.anchoredComments(
            widget.post,
            target.parent,
            level: 1,
          );
        }
      }
      if (!mounted) return;

      for (final comment in [...page.comments, ...?parentPage?.comments]) {
        _applyVote(comment);
      }
      setState(() {
        _mergeComments(_comments, parentPage?.comments ?? const []);
        if (target!.level <= 1) {
          _mergeComments(_comments, page.comments);
        } else {
          final parent = _findComment(_comments, target.parent);
          if (parent != null) {
            parent.repliesLoaded = true;
            final known = parent.replies.map((reply) => reply.id).toSet();
            for (final reply in page.comments) {
              if (reply.id != parent.id && known.add(reply.id)) {
                parent.replies.add(reply);
              }
            }
            if (parent.childrenTotal < parent.replies.length) {
              parent.childrenTotal = parent.replies.length;
            }
          }
        }
      });
      final revealed = _findComment(_comments, id);
      if (revealed != null) _openNotifiedComment(revealed);
    } catch (e) {
      // A comment can be deleted between the notification and the tap; leave
      // the regular comment list in place instead of showing an error page.
      logError('Failed to open the notified comment: $e');
    } finally {
      _focusLoading = false;
    }
  }

  /// Adds [incoming] to [target], skipping ids that are already present.
  void _mergeComments(List<Comment> target, List<Comment> incoming) {
    final known = <String>{};
    void collect(List<Comment> comments) {
      for (final comment in comments) {
        if (comment.id.isNotEmpty) known.add(comment.id);
        collect(comment.replies);
      }
    }

    collect(target);
    for (final comment in incoming) {
      if (comment.id.isEmpty || !known.add(comment.id)) continue;
      target.add(comment);
    }
  }

  /// Shows the comment the page was opened for, once.
  void _openNotifiedComment(Comment comment) {
    if (_focusRevealed) return;
    _focusRevealed = true;
    // It is what the reader asked to see, even when the "Hide offensive
    // comments" placeholder would otherwise mask it.
    comment.offensiveRevealed = true;
    _revealComment(comment);
  }

  /// Marks every loaded comment in [commentId]'s thread as followed. Used after
  /// posting a reply when "Follow thread on reply" is enabled.
  void _markThreadFollowing(String commentId) {
    final target = _findComment(_comments, commentId);
    if (target == null) return;
    _setThreadFollowing(target, true);
  }

  /// Updates the followed state of every comment sharing [target]'s thread.
  void _setThreadFollowing(Comment target, bool value) {
    final threadId = target.threadId;
    void apply(Comment comment) {
      final sameThread = threadId.isNotEmpty
          ? comment.threadId == threadId
          : identical(comment, target);
      if (sameThread) comment.followingThread = value;
      for (final reply in comment.replies) {
        apply(reply);
      }
    }

    for (final comment in _comments) {
      apply(comment);
    }
    setState(() {});
  }

  /// Applies the user's vote optimistically. Tapping the active arrow clears
  /// the vote, exactly like the original app's comment vote toggle.
  Future<void> _vote(Comment comment, int score) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Log in to vote on comments')),
      );
      return;
    }

    final previous = comment.applyVote(score);
    setState(() {});

    try {
      await app.api.likeComment(
        comment.id,
        comment.voteState,
        feedId: widget.post.feedId,
      );
    } catch (e) {
      comment.voteState = previous.voteState;
      comment.likeCount = previous.likeCount;
      comment.dislikeCount = previous.dislikeCount;
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
      return;
    }

    if (comment.voteState == 0) {
      _commentVotes.remove(comment.id);
    } else {
      _commentVotes[comment.id] = comment.voteState;
    }
    // A local cache failure must not undo a vote the server accepted.
    try {
      await app.db.setCommentVote(comment.id, comment.voteState);
    } catch (e) {
      logError('Failed to cache comment vote: $e');
    }
  }

  String _commentBody(Comment comment) {
    if (comment.isDeleted) return '';
    if (comment.text.trim().isNotEmpty) return comment.text;
    if (comment.mediaText.trim().isNotEmpty) return comment.mediaText;
    return '';
  }

  String _commentLink(Comment comment) {
    final permalink = comment.permalink.trim();
    if (permalink.isEmpty) return widget.post.link;
    if (permalink.startsWith('http')) return permalink;
    if (permalink.startsWith('//')) return 'https:$permalink';
    return 'https://$permalink';
  }

  Future<void> _shareComment(Comment comment) async {
    final link = _commentLink(comment);
    final renderBox = context.findRenderObject();
    final origin = renderBox is RenderBox && renderBox.hasSize
        ? renderBox.localToGlobal(Offset.zero) & renderBox.size
        : null;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: link,
          title: 'Share comment',
          subject: '9GAG comment',
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      // Desktop/web may not have a share target; fall back to the clipboard.
      logError('Failed to share comment: $e');
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Comment link copied')));
      }
    }
  }

  Future<void> _copyCommentLink(Comment comment) async {
    await Clipboard.setData(ClipboardData(text: _commentLink(comment)));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Comment link copied')));
    }
  }

  Future<void> _copyCommentText(Comment comment) async {
    final text = _commentBody(comment);
    if (text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Nothing to copy')));
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Comment text copied')));
    }
  }

  /// Saves the image, GIF or video attached to [comment] to the gallery,
  /// exactly like the download action in the post menu.
  Future<void> _downloadCommentMedia(Comment comment) async {
    final url = comment.downloadableMediaUrl;
    if (url.isEmpty) {
      _showMessage('No media to download');
      return;
    }
    try {
      await saveMediaToGallery(
        url: url,
        name: comment.id,
        isVideo: comment.downloadableMediaIsVideo,
      );
      _showMessage('Saved to gallery');
    } catch (e) {
      logError('Failed to download comment media: $e');
      _showMessage('Download failed: $e');
    }
  }

  Future<void> _followThread(Comment comment, bool follow) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Log in to follow threads')));
      return;
    }
    final threadId = comment.threadId.isNotEmpty
        ? comment.threadId
        : comment.id;
    try {
      final following = await app.api.followThread(threadId, follow: follow);
      _setThreadFollowing(comment, following);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(following ? 'Following thread' : 'Thread unfollowed'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _reportComment(Comment comment) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Log in to report comments')),
      );
      return;
    }
    final reason = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Report comment'),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final option in _reportReasons)
                ListTile(
                  dense: true,
                  title: Text(option.label),
                  onTap: () => Navigator.pop(dialogContext, option.code),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await app.api.reportComment(
        commentId: comment.id,
        url: widget.post.url,
        reportType: reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Comment reported')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _blockCommentUser(Comment comment) async {
    final accountId = comment.user.accountId;
    if (accountId.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Cannot block this user')));
      return;
    }
    final app = context.read<AppState>();
    await app.blockUserAccount(accountId);
    if (!mounted) return;
    _holdReadingPosition();
    setState(() => _removeCommentsByAccount(_comments, accountId));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('User blocked')));
  }

  void _removeCommentsByAccount(List<Comment> comments, String accountId) {
    for (var i = comments.length - 1; i >= 0; i--) {
      final comment = comments[i];
      _removeCommentsByAccount(comment.replies, accountId);
      if (comment.user.accountId == accountId) {
        comments.removeAt(i);
      }
    }
  }

  Future<void> _editComment(Comment comment) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      _showMessage('Log in to edit comments');
      return;
    }
    if (comment.hasMedia) {
      _showMessage('Media comments cannot be edited');
      return;
    }
    final current = _commentBody(comment).trim();
    if (current.isEmpty) {
      _showMessage('This comment has nothing to edit');
      return;
    }
    final hasReplies = _hasReplies(comment);
    final edited = await showEditCommentDialog(
      context,
      initialText: current,
      hasReplies: hasReplies,
    );
    if (edited == null || !mounted) return;
    if (edited == current) {
      _showMessage('No changes');
      return;
    }

    final parentId = comment.repostParent;
    final text = comment.editText(edited);
    final follow = comment.followingThread;
    final inheritedTarget = _replyTargets[comment.id];
    try {
      // Add the replacement first so a failed create leaves the original
      // comment untouched.
      final posted = await app.api.addComment(
        widget.post,
        text,
        parent: parentId,
        follow: follow,
      );
      if (posted == null || posted.id.isEmpty) {
        throw ApiException('The edited comment could not be posted.');
      }
      try {
        await app.api.deleteComment(comment.id, postUrl: widget.post.url);
      } catch (e) {
        // Never leave two visible copies when replacing the old comment
        // failed. If this rollback also fails the error message below tells
        // the user to remove the new copy.
        try {
          await app.api.deleteComment(posted.id, postUrl: widget.post.url);
        } catch (rollbackError) {
          logError('Failed to roll back edited comment copy: $rollbackError');
        }
        rethrow;
      }
      if (!mounted) return;
      _replyTargets.remove(comment.id);
      if (inheritedTarget != null) {
        _replyTargets[posted.id] = inheritedTarget;
      }
      setState(() {
        _commentVotes.remove(comment.id);
        if (hasReplies) {
          // The old thread stays as a deleted placeholder so its replies
          // remain readable; the replacement sits right below it.
          comment.isDeleted = true;
          _insertCommentAfter(_comments, comment.id, posted);
          if (parentId.isNotEmpty) {
            final parent = _findComment(_comments, parentId);
            if (parent != null) {
              parent.childrenTotal += 1;
              parent.repliesLoaded = true;
            }
          }
        } else {
          _replaceCommentInTree(_comments, comment.id, posted);
        }
      });
      try {
        await app.db.setCommentVote(comment.id, 0);
      } catch (e) {
        logError('Failed to clear edited comment vote: $e');
      }
      _showMessage('Comment edited');
      _revealPostedComment(posted);
    } catch (e) {
      if (mounted) _showMessage('Could not edit comment: $e');
    }
  }

  Future<void> _deleteComment(Comment comment) async {
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      _showMessage('Log in to delete comments');
      return;
    }
    final confirmed = await confirmDestructiveAction(
      context,
      title: 'Delete comment?',
      message:
          'This comment will be permanently deleted. This cannot be undone.',
    );
    if (!confirmed || !mounted) return;
    try {
      await app.api.deleteComment(comment.id, postUrl: widget.post.url);
      if (!mounted) return;
      final hasReplies = _hasReplies(comment);
      setState(() {
        _commentVotes.remove(comment.id);
        if (hasReplies) {
          // 9GAG keeps a deleted comment as a placeholder while its replies
          // are still there, so the thread stays readable.
          comment.isDeleted = true;
        } else {
          _removeCommentFromTree(_comments, comment.id);
        }
      });
      // The cached vote is irrelevant once the comment is gone.
      try {
        await app.db.setCommentVote(comment.id, 0);
      } catch (e) {
        logError('Failed to clear deleted comment vote: $e');
      }
      _showMessage('Comment deleted');
    } catch (e) {
      if (mounted) _showMessage(e.toString());
    }
  }

  /// Removes [commentId] from [comments] or one of its reply lists,
  /// decrementing the parent's reply count on the way back up.
  bool _removeCommentFromTree(List<Comment> comments, String commentId) {
    for (var i = 0; i < comments.length; i++) {
      final comment = comments[i];
      if (comment.id == commentId) {
        comments.removeAt(i);
        return true;
      }
      if (_removeCommentFromTree(comment.replies, commentId)) {
        if (comment.childrenTotal > 0) comment.childrenTotal -= 1;
        return true;
      }
    }
    return false;
  }

  /// Replaces [commentId] in the loaded tree with [replacement].
  bool _replaceCommentInTree(
    List<Comment> comments,
    String commentId,
    Comment replacement,
  ) {
    for (var i = 0; i < comments.length; i++) {
      final comment = comments[i];
      if (comment.id == commentId) {
        comments[i] = replacement;
        return true;
      }
      if (_replaceCommentInTree(comment.replies, commentId, replacement)) {
        return true;
      }
    }
    return false;
  }

  /// Inserts [replacement] immediately after [commentId] in the loaded tree.
  bool _insertCommentAfter(
    List<Comment> comments,
    String commentId,
    Comment replacement,
  ) {
    for (var i = 0; i < comments.length; i++) {
      final comment = comments[i];
      if (comment.id == commentId) {
        comments.insert(i + 1, replacement);
        return true;
      }
      if (_insertCommentAfter(comment.replies, commentId, replacement)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _showCommentActions(Comment comment) async {
    FocusScope.of(context).unfocus();
    final app = context.read<AppState>();
    final threadId = comment.threadId.isNotEmpty
        ? comment.threadId
        : comment.id;
    Future<bool>? followStatus;
    if (app.isLoggedIn && threadId.isNotEmpty) {
      followStatus = app.api
          .isFollowingThread(threadId)
          .timeout(const Duration(seconds: 3))
          .then((value) {
            comment.followingThread = value;
            return value;
          })
          .catchError((_) => comment.followingThread);
    }
    final ownAccountId = app.user?.accountId ?? '';
    final canReport =
        comment.user.accountId.isEmpty ||
        comment.user.accountId != ownAccountId;
    final canBlock =
        comment.user.accountId.isNotEmpty &&
        comment.user.accountId != ownAccountId;
    final canCopyText = _commentBody(comment).trim().isNotEmpty;
    final canDelete =
        app.isLoggedIn && !comment.isDeleted && comment.isOwnedBy(app.user);
    final canEdit = canDelete && !comment.hasMedia && canCopyText;

    final action = await showCommentActionsSheet(
      context: context,
      comment: comment,
      canReport: canReport,
      canBlock: canBlock,
      canCopyText: canCopyText,
      canDelete: canDelete,
      canEdit: canEdit,
      followStatus: followStatus,
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'profile':
        _openUser(comment.user);
      case 'share':
        await _shareComment(comment);
      case 'copy-link':
        await _copyCommentLink(comment);
      case 'copy-text':
        await _copyCommentText(comment);
      case 'download':
        await _downloadCommentMedia(comment);
      case 'follow':
        await _followThread(comment, true);
      case 'unfollow':
        await _followThread(comment, false);
      case 'report':
        await _reportComment(comment);
      case 'block':
        await _blockCommentUser(comment);
      case 'edit':
        await _editComment(comment);
      case 'delete':
        await _deleteComment(comment);
    }
  }

  void _startReply(Comment comment) {
    setState(() {
      _replyTo = comment.id;
      _replyToName = comment.user.handle;
    });
    _focus.requestFocus();
  }

  void _cancelReply() {
    setState(() {
      _replyTo = '';
      _replyToName = '';
    });
  }

  /// Follows the opening keyboard with the comment that is being answered,
  /// which would otherwise end up behind it.
  bool _onListResized(ScrollMetricsNotification notification) {
    _scheduleThreadUpdate();
    final height = notification.metrics.viewportDimension;
    final shrunk = height < _viewportHeight;
    _viewportHeight = height;
    if (!shrunk || !_focus.hasFocus || _replyTo.isEmpty) return false;
    final target = _findComment(_comments, _replyTo);
    final row = target == null ? null : commentRowBox(target);
    if (row == null) return false;
    final top = revealOffsetOf(row);
    final wanted = math.min(top, top + row.size.height - height);
    if (wanted > _scroll.offset) _scroll.jumpTo(wanted);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final composer = CommentComposer(
      controller: _controller,
      focusNode: _focus,
      replyingTo: _replyTo.isEmpty
          ? null
          : _replyToName.isEmpty
          ? 'comment'
          : '@$_replyToName',
      attachment: _attachment,
      uploading: _uploadingAttachment,
      picking: _pickingAttachment,
      sending: _sending,
      isLoggedIn: app.isLoggedIn,
      onCancelReply: _cancelReply,
      onPickAttachment: _pickAttachment,
      onRemoveAttachment: _clearAttachment,
      onSend: _send,
    );
    final list = _list(app.settings);
    if (!widget.embedded) {
      return Scaffold(
        appBar: AppBar(title: Text('Comments (${widget.post.commentsCount})')),
        body: Column(
          children: [
            Expanded(
              child: RefreshIndicator(onRefresh: _load, child: list),
            ),
            composer,
          ],
        ),
      );
    }
    // Pull-to-refresh would fight the viewer's swipe-down gesture, so the
    // embedded thread leaves refreshing to reopening the post.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => widget.onInteract?.call(),
      child: Column(
        children: [
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollStartNotification) {
                  widget.onInteract?.call();
                }
                return false;
              },
              child: list,
            ),
          ),
          composer,
        ],
      ),
    );
  }

  Widget _list(SettingsStore settings) {
    // Every rebuild can move threads around: a toggle, new replies, a deleted
    // comment.
    _scheduleThreadUpdate();
    final header = widget.header;
    return Stack(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: _onListResized,
          child: CustomScrollView(
            controller: _scroll,
            // Only refines how the surrounding configuration scrolls.
            physics: const SettledScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              if (header != null) SliverToBoxAdapter(child: header),
              ..._content(settings),
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: ListenableBuilder(
            listenable: Listenable.merge([_currentThread, _focus]),
            builder: (context, _) {
              final thread = _currentThread.value;
              final hasNext =
                  _next != null ||
                  _comments.isNotEmpty && !identical(thread, _comments.last);
              return ThreadControls(
                visible: thread != null && !_focus.hasFocus,
                onCollapse: _collapseCurrentThread,
                onNext: hasNext ? _scrollToNextThread : null,
                onPrevious: _scrollToPreviousThread,
              );
            },
          ),
        ),
      ],
    );
  }

  /// The slivers below the header: the comments, or what stands in for them.
  List<Widget> _content(SettingsStore settings) {
    final Widget? placeholder;
    if (_loading) {
      placeholder = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      placeholder = ErrorState(message: _error!, onRetry: _load);
    } else if (_comments.isEmpty) {
      placeholder = const EmptyState(
        message: 'No comments yet. Be the first!',
        icon: Icons.mode_comment_outlined,
      );
    } else {
      placeholder = null;
    }
    if (placeholder != null) {
      return [SliverFillRemaining(hasScrollBody: false, child: placeholder)];
    }
    return [
      if (_comments.length > 1)
        SliverToBoxAdapter(
          child: CollapseAllBar(
            allCollapsed: _allCollapsed,
            onChanged: _setAllCollapsed,
          ),
        ),
      SliverScrollAnchor(
        key: _anchorKey,
        sliver: SliverList.builder(
          itemCount: _comments.length,
          findChildIndexCallback: (key) {
            final index = key is CommentThreadKey
                ? _comments.indexWhere((c) => identical(c, key.value))
                : -1;
            return index < 0 ? null : index;
          },
          // A thread kept alive off screen would report the position it had
          // when it left.
          addAutomaticKeepAlives: false,
          itemBuilder: (context, index) => _thread(
            _comments[index],
            hideOffensive: settings.hideOffensiveComments,
          ),
        ),
      ),
      if (_next != null) SliverToBoxAdapter(child: _moreCommentsFooter()),
      // Lets the last row be scrolled clear of the floating thread controls.
      const SliverToBoxAdapter(child: SizedBox(height: 72)),
    ];
  }

  Widget _thread(Comment comment, {required bool hideOffensive}) {
    return CommentThread(
      key: CommentThreadKey(comment),
      node: _treeOf(comment),
      hideOffensive: hideOffensive,
      highlight: _highlight,
      motion: _motion,
      onOpenUser: _openUser,
      onToggle: _toggleComment,
      onCollapse: (node) => _setCollapsed(node.comment, true),
      onVote: _vote,
      onReply: _startReply,
      onLoadReplies: () => _loadReplies(comment, more: comment.repliesLoaded),
      onShowActions: _showCommentActions,
      onRevealOffensive: (comment) =>
          setState(() => comment.offensiveRevealed = true),
    );
  }

  Widget _moreCommentsFooter() {
    if (_loadingMore) {
      return const SizedBox(
        height: 56,
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return Column(
      children: [
        if (_loadMoreFailed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Could not load more comments',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        SizedBox(
          height: 56,
          child: Center(
            child: TextButton(
              onPressed: _loadMoreComments,
              child: const Text('Load more comments'),
            ),
          ),
        ),
      ],
    );
  }

  void _openUser(AppUser user) {
    if (!user.hasProfile) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ProfilePage(user: user)));
  }
}

enum _AttachmentChoice { imageGallery, videoGallery, imageCamera, videoCamera }
