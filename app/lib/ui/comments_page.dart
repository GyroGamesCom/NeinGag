import 'dart:async';
import 'dart:io';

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
import '../models/api_models.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'comments/comment_actions_sheet.dart';
import 'comments/comment_thread.dart';
import 'comments/edit_comment_dialog.dart';
import 'horizontal_swipe_detector.dart';
import 'profile/profile_page.dart';
import 'widgets.dart';

class CommentsPage extends StatefulWidget {
  const CommentsPage({
    super.key,
    required this.post,
    this.embedded = false,
    this.focusCommentId,
    this.onInteract,
    this.onThreadFocusChanged,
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

  /// Called when a focused "Continue this thread" view opens or closes. The
  /// host can use it to suspend its own right-swipe gesture while the nested
  /// thread should handle the swipe instead.
  final ValueChanged<bool>? onThreadFocusChanged;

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

  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// Identifies the comment that was just posted so it can be scrolled into
  /// view after the next build.
  final _postedKey = GlobalKey();
  String? _postedId;

  /// Comment opened from a notification, scrolled to once it is loaded.
  final _focusKey = GlobalKey();
  String? _focusId;
  bool _focusRevealed = false;
  bool _focusLoading = false;
  bool _focusAnchorAttempted = false;

  List<Comment> _comments = [];
  Map<String, int> _commentVotes = {};

  /// Focused threads opened with "Continue this thread". Each entry renders a
  /// deeper comment as a fresh root and remembers the scroll offset to restore
  /// when going back to it.
  final List<({String commentId, double scrollOffset})> _threadStack = [];
  double _allCommentsOffset = 0;
  bool? _reportedThreadFocus;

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

  final _picker = ImagePicker();
  _CommentAttachment? _attachment;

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
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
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
          _next = page.next;
          _pruneThreadStack();
        });
        _notifyThreadFocusChanged();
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

  void _toggleReplies(CommentTreeNode node) {
    final comment = node.comment;
    if (node.totalReplies <= 0) return;
    if (node.isRoot && !comment.repliesLoaded) {
      if (!comment.loadingReplies) _loadReplies(comment);
      return;
    }
    setState(() => comment.collapsed = !comment.collapsed);
  }

  Future<void> _loadMoreComments() async {
    if (_next == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await context.read<AppState>().api.comments(
        widget.post,
        cursor: _next,
      );
      if (!mounted) return;
      setState(() {
        for (final comment in page.comments) {
          _applyVote(comment);
        }
        _comments.addAll(page.comments);
        _next = page.next;
        _loadingMore = false;
      });
      unawaited(_revealFocusedComment());
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not load comments: $e')));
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
        _postedId = posted.id.isEmpty ? null : posted.id;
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
          parent.collapsed = false;
        }
        // The answered row may itself be collapsed; open it so the new nested
        // reply is rendered and can be scrolled into view.
        replyTarget?.collapsed = false;
      });
      if (posted != null && replyTarget != null) {
        // A reply to a comment at the nesting cutoff would sit behind the
        // "Continue this thread" link, so open that thread to show it.
        final depth = _currentDepthInView(
          replyTarget,
          context.read<AppState>().settings.nestSubReplies,
        );
        if (depth != null && depth >= CommentThread.maxInlineDepth) {
          _focusThread(replyTarget.id);
        }
      }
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
        // A media comment's picture can be missing from the create response;
        // the comment list always carries it.
        if (media != null && !posted.hasMedia) {
          await _refreshComments();
        }
        _revealPostedComment();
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
        _attachment = _CommentAttachment(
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

  /// Brings the just-posted comment into view after the list rebuilds, so a
  /// reply does not leave the reader looking at their old scroll position.
  void _revealPostedComment() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _postedKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.3,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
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
        _next = page.next;
        _pruneThreadStack();
      });
      _notifyThreadFocusChanged();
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

  /// Finds [id] in [root]'s rendered tree, together with its nesting depth.
  ({CommentTreeNode node, int depth})? _findNodeInfo(
    CommentTreeNode root,
    String id, [
    int depth = 0,
  ]) {
    if (root.comment.id == id) return (node: root, depth: depth);
    for (final child in root.replies) {
      final found = _findNodeInfo(child, id, depth + 1);
      if (found != null) return found;
    }
    return null;
  }

  /// The rendered nodes from [root] down to [id], or null when [id] is not in
  /// the tree.
  List<CommentTreeNode>? _nodePath(CommentTreeNode root, String id) {
    if (root.comment.id == id) return [root];
    for (final child in root.replies) {
      final path = _nodePath(child, id);
      if (path != null) return [root, ...path];
    }
    return null;
  }

  /// Finds [comment]'s row in its current rendered thread.
  CommentTreeNode? _displayNode(Comment comment) {
    final root = _topLevelThreadOf(comment);
    if (root == null) return null;
    final tree = buildCommentTree(
      root,
      nestSubReplies: context.read<AppState>().settings.nestSubReplies,
      replyTargets: _replyTargets,
    );
    return _findNodeInfo(tree, comment.id)?.node;
  }

  /// Depth at which [comment] is drawn in the currently focused view, or null
  /// when it is not part of the loaded tree.
  int? _currentDepthInView(Comment comment, bool nestSubReplies) {
    final root = _topLevelThreadOf(comment);
    if (root == null) return null;
    final tree = buildCommentTree(
      root,
      nestSubReplies: nestSubReplies,
      replyTargets: _replyTargets,
    );
    final info = _findNodeInfo(tree, comment.id);
    if (info == null) return null;
    if (_threadStack.isEmpty) return info.depth;
    final focus = _findNodeInfo(tree, _threadStack.last.commentId);
    if (focus == null) return info.depth;
    return info.depth - focus.depth;
  }

  /// The row shown as the root of the focused thread, if any.
  CommentTreeNode? _focusedNode(bool nestSubReplies) {
    if (_threadStack.isEmpty) return null;
    final comment = _findComment(_comments, _threadStack.last.commentId);
    if (comment == null) return null;
    final root = _topLevelThreadOf(comment);
    if (root == null) return null;
    final tree = buildCommentTree(
      root,
      nestSubReplies: nestSubReplies,
      replyTargets: _replyTargets,
    );
    return _findNodeInfo(tree, comment.id)?.node;
  }

  double get _currentScrollOffset => _scroll.hasClients ? _scroll.offset : 0;

  void _saveCurrentScroll() {
    if (_threadStack.isNotEmpty) {
      final last = _threadStack.last;
      _threadStack[_threadStack.length - 1] = (
        commentId: last.commentId,
        scrollOffset: _currentScrollOffset,
      );
    } else {
      _allCommentsOffset = _currentScrollOffset;
    }
  }

  void _notifyThreadFocusChanged() {
    final focused = _threadStack.isNotEmpty;
    if (_reportedThreadFocus == focused) return;
    _reportedThreadFocus = focused;
    widget.onThreadFocusChanged?.call(focused);
  }

  void _focusThread(String commentId) {
    _saveCurrentScroll();
    setState(() {
      _threadStack.add((commentId: commentId, scrollOffset: 0));
    });
    _restoreScroll(0);
    _notifyThreadFocusChanged();
  }

  void _openFocusedThread(CommentTreeNode node) =>
      _focusThread(node.comment.id);

  void _exitFocusedThread() {
    if (_threadStack.isEmpty) return;
    setState(() => _threadStack.removeLast());
    final offset = _threadStack.isNotEmpty
        ? _threadStack.last.scrollOffset
        : _allCommentsOffset;
    _restoreScroll(offset);
    _notifyThreadFocusChanged();
  }

  void _restoreScroll(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(
        offset.clamp(0.0, _scroll.position.maxScrollExtent).toDouble(),
      );
    });
  }

  /// Drops focused views whose comment no longer exists after a mutation.
  void _pruneThreadStack() {
    while (_threadStack.isNotEmpty &&
        _findComment(_comments, _threadStack.last.commentId) == null) {
      _threadStack.removeLast();
    }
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
      _revealCommentNode(loaded);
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

      setState(() {
        _mergeComments(_comments, parentPage?.comments ?? const []);
        if (target!.level <= 1) {
          _mergeComments(_comments, page.comments);
        } else {
          final parent = _findComment(_comments, target.parent);
          if (parent != null) {
            parent.repliesLoaded = true;
            parent.collapsed = false;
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
      if (revealed != null) _revealCommentNode(revealed);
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

  /// Scrolls [comment] into view and marks it as the highlighted row.
  void _revealCommentNode(Comment comment) {
    if (_focusRevealed) return;
    final nestSubReplies = context.read<AppState>().settings.nestSubReplies;
    final root = _topLevelThreadOf(comment);
    List<CommentTreeNode>? path;
    if (root != null) {
      final tree = buildCommentTree(
        root,
        nestSubReplies: nestSubReplies,
        replyTargets: _replyTargets,
      );
      path = _nodePath(tree, comment.id);
    }
    setState(() {
      _expandPath(_comments, comment.id);
      // A notified comment is what the reader asked to see, even when the
      // "Hide offensive comments" placeholder would otherwise mask it.
      if (comment.isOffensive) comment.offensiveRevealed = true;
    });
    // Rows past the inline nesting cutoff are never built in the full list,
    // which used to leave the reveal scrolling to the "Load more comments"
    // footer without finding the target. Opening its parent as a focused
    // thread keeps the notified reply (now one level deep) visible in context.
    if (path != null && path.length - 1 > CommentThread.maxInlineDepth) {
      _focusThread(path[path.length - 2].comment.id);
    }
    _scrollToFocusKey(attempt: 0);
  }

  /// The comment list is lazy, so a target further down has no render object
  /// yet. Step through the list until it is built and then let
  /// [Scrollable.ensureVisible] center it exactly.
  void _scrollToFocusKey({required int attempt}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focusRevealed) return;
      final target = _focusKey.currentContext;
      if (target != null) {
        _focusRevealed = true;
        Scrollable.ensureVisible(
          target,
          alignment: 0.25,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
      if (attempt >= 40 || !_scroll.hasClients) return;
      final position = _scroll.position;
      final next = (position.pixels + position.viewportDimension * 0.85).clamp(
        0.0,
        position.maxScrollExtent,
      );
      if (next <= position.pixels + 1) return;
      _scroll.jumpTo(next);
      _scrollToFocusKey(attempt: attempt + 1);
    });
  }

  /// Expands every thread on the path to [id] so the highlighted row is
  /// actually laid out.
  bool _expandPath(List<Comment> comments, String id) {
    for (final comment in comments) {
      if (comment.id == id) return true;
      if (_expandPath(comment.replies, id)) {
        comment.collapsed = false;
        comment.repliesLoaded = true;
        return true;
      }
    }
    return false;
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
    setState(() {
      _removeCommentsByAccount(_comments, accountId);
      _pruneThreadStack();
    });
    _notifyThreadFocusChanged();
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
              parent.collapsed = false;
            }
          }
        } else {
          _replaceCommentInTree(_comments, comment.id, posted);
        }
        _postedId = posted.id;
        _pruneThreadStack();
      });
      _notifyThreadFocusChanged();
      try {
        await app.db.setCommentVote(comment.id, 0);
      } catch (e) {
        logError('Failed to clear edited comment vote: $e');
      }
      _showMessage('Comment edited');
      _revealPostedComment();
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
        _pruneThreadStack();
      });
      _notifyThreadFocusChanged();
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

  @override
  Widget build(BuildContext context) {
    final focused = _threadStack.isNotEmpty;
    final Widget page;
    if (widget.embedded) {
      page = Listener(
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
                child: _body(),
              ),
            ),
            _composer(),
          ],
        ),
      );
    } else {
      page = Scaffold(
        appBar: AppBar(
          leading: focused
              ? IconButton(
                  tooltip: 'Back to all comments',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _exitFocusedThread,
                )
              : null,
          title: Text(
            focused ? 'Thread' : 'Comments (${widget.post.commentsCount})',
          ),
        ),
        body: _content(),
      );
    }
    return HorizontalSwipeDetector(
      direction: SwipeDirection.right,
      enabled: focused,
      onSwipe: _exitFocusedThread,
      child: PopScope(
        canPop: !focused,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _threadStack.isNotEmpty) _exitFocusedThread();
        },
        child: page,
      ),
    );
  }

  Widget _focusedHeader() {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back to all comments',
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: _exitFocusedThread,
          ),
          Text(
            'Thread',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    return Column(
      children: [
        Expanded(child: _body()),
        _composer(),
      ],
    );
  }

  Widget _composer() {
    final app = context.watch<AppState>();
    final attachment = _attachment;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (attachment != null) _attachmentPreview(attachment),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Add photo, GIF or video',
                  onPressed: _sending || _pickingAttachment
                      ? null
                      : _pickAttachment,
                  icon: _pickingAttachment
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.image_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: _replyTo.isEmpty
                          ? 'Add a comment…'
                          : 'Replying to ${_replyToName.isEmpty ? 'comment' : '@$_replyToName'}…',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
        if (!app.isLoggedIn)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Browsing as guest — log in to post',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }

  Widget _attachmentPreview(_CommentAttachment attachment) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 0),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 56,
              height: 56,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (attachment.isVideo)
                    const ColoredBox(
                      color: Colors.black,
                      child: Center(
                        child: Icon(
                          Icons.play_circle_fill,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    )
                  else
                    Image.file(
                      File(attachment.file.path),
                      fit: BoxFit.cover,
                      cacheWidth: 168,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                  if (attachment.isGif)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          child: Text(
                            'GIF',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _uploadingAttachment
                      ? 'Uploading…'
                      : attachment.upload != null
                      ? 'Ready to send'
                      : '${attachment.kindLabel} · '
                            '${_formatBytes(attachment.sizeBytes)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove attachment',
            onPressed: _sending ? null : _clearAttachment,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }

  /// The comment row currently highlighted: the one just posted, or the one a
  /// notification opened.
  String? get _highlightCommentId => _postedId ?? _focusId;

  Key? get _highlightKey => _postedId != null ? _postedKey : _focusKey;

  Widget _body() {
    if (_loading) {
      final header = widget.header;
      if (header == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          header,
          const SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }
    if (_error != null) {
      final header = widget.header;
      if (header == null) {
        return ErrorState(message: _error!, onRetry: _load);
      }
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          header,
          SizedBox(
            height: 200,
            child: ErrorState(message: _error!, onRetry: _load),
          ),
        ],
      );
    }
    if (_comments.isEmpty) {
      final header = widget.header;
      if (header == null) {
        return const EmptyState(
          message: 'No comments yet. Be the first!',
          icon: Icons.mode_comment_outlined,
        );
      }
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          header,
          const SizedBox(
            height: 180,
            child: EmptyState(
              message: 'No comments yet. Be the first!',
              icon: Icons.mode_comment_outlined,
            ),
          ),
        ],
      );
    }

    final tiles = <Widget>[];
    final hideOffensive = context.select<AppState, bool>(
      (app) => app.settings.hideOffensiveComments,
    );
    final nestSubReplies = context.select<AppState, bool>(
      (app) => app.settings.nestSubReplies,
    );
    final focused = _focusedNode(nestSubReplies);
    if (focused != null) {
      tiles.add(_threadTile(focused, hideOffensive: hideOffensive));
    } else {
      final header = widget.header;
      if (header != null) tiles.add(header);
      if (_threadStack.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _threadStack.isEmpty) return;
          setState(_pruneThreadStack);
          _notifyThreadFocusChanged();
        });
      }
      for (final c in _comments) {
        tiles.add(
          _threadTile(
            buildCommentTree(
              c,
              nestSubReplies: nestSubReplies,
              replyTargets: _replyTargets,
            ),
            hideOffensive: hideOffensive,
          ),
        );
      }
      if (_next != null) {
        tiles.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: _loadingMore
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: _loadMoreComments,
                      child: const Text('Load more comments'),
                    ),
            ),
          ),
        );
      }
    }
    final list = ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: tiles,
    );
    if (focused != null && widget.embedded) {
      return Column(
        children: [
          _focusedHeader(),
          Expanded(child: list),
        ],
      );
    }
    // Pull-to-refresh would fight the viewer's swipe-down gesture, so the
    // embedded thread leaves refreshing to reopening the post.
    if (widget.embedded) return list;
    return RefreshIndicator(onRefresh: _load, child: list);
  }

  Widget _threadTile(CommentTreeNode node, {required bool hideOffensive}) {
    return CommentThread(
      node: node,
      depth: 0,
      hideOffensive: hideOffensive,
      highlightCommentId: _highlightCommentId,
      highlightKey: _highlightKey,
      onOpenUser: _openUser,
      onToggleReplies: _toggleReplies,
      onVote: _vote,
      onReply: (comment) {
        setState(() {
          _replyTo = comment.id;
          _replyToName = comment.user.handle;
        });
        _focus.requestFocus();
      },
      onLoadReplies: (node, more) => _loadReplies(node.thread, more: more),
      onShowActions: _showCommentActions,
      onRevealOffensive: (comment) =>
          setState(() => comment.offensiveRevealed = true),
      onContinueThread: _openFocusedThread,
    );
  }

  void _openUser(AppUser user) {
    if (!user.hasProfile) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ProfilePage(user: user)));
  }
}

/// The single image/GIF/video staged in the comment composer.
class _CommentAttachment {
  _CommentAttachment({
    required this.file,
    required this.sizeBytes,
    required this.isVideo,
  });

  final XFile file;
  final int sizeBytes;
  final bool isVideo;

  /// Set once the media service has accepted the file, so retrying a failed
  /// comment post does not upload it again.
  CommentMediaUpload? upload;

  bool get isGif => p.extension(file.path).toLowerCase() == '.gif';

  String get kindLabel => isVideo
      ? 'Video'
      : isGif
      ? 'GIF'
      : 'Image';
}

enum _AttachmentChoice { imageGallery, videoGallery, imageCamera, videoCamera }

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).ceil()} KB';
}
