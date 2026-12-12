import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/log.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'comments/comment_actions_sheet.dart';
import 'comments/comment_thread.dart';
import 'profile/profile_page.dart';
import 'widgets.dart';

class CommentsPage extends StatefulWidget {
  const CommentsPage({
    super.key,
    required this.post,
    this.embedded = false,
    this.onInteract,
  });

  final Post post;

  /// When true the comment thread is rendered without its own Scaffold/AppBar,
  /// so it can sit underneath a playing video or image.
  final bool embedded;

  /// Called when the user touches or scrolls the comment area.
  final VoidCallback? onInteract;

  @override
  State<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends State<CommentsPage> {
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

  List<Comment> _comments = [];
  Map<String, int> _commentVotes = {};
  bool _loading = true;
  String? _error;
  String _replyTo = '';
  String _replyToName = '';
  String? _next;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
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
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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
    setState(() => comment.loadingReplies = true);
    try {
      final page = await context.read<AppState>().api.replies(
        comment,
        cursor: more ? comment.childrenNext : null,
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
    } catch (e) {
      if (!mounted) return;
      setState(() => comment.loadingReplies = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not load replies: $e')));
    }
  }

  void _toggleReplies(Comment comment) {
    if (comment.childrenTotal <= 0) return;
    if (!comment.repliesLoaded) {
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
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not load comments: $e')));
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Log in to comment')));
      return;
    }
    final parentId = _replyTo;
    final follow = app.settings.followThreadOnReply;
    // Sending is a single action: close the keyboard right away instead of
    // leaving the composer focused while the request and list update finish.
    _focus.unfocus();
    try {
      final posted = await app.api.addComment(
        widget.post,
        text,
        parent: parentId,
        follow: follow,
      );
      if (!mounted) return;
      _controller.clear();
      final parent = parentId.isEmpty
          ? null
          : _findComment(_comments, parentId);
      setState(() {
        _replyTo = '';
        _replyToName = '';
        if (posted == null) return;
        _postedId = posted.id.isEmpty ? null : posted.id;
        if (parentId.isEmpty) {
          // A new top-level comment goes on top, like in the original app.
          _comments.insert(0, posted);
        } else if (parent != null) {
          final known = parent.replies.any((reply) => reply.id == posted.id);
          if (!known) {
            // Show the reply immediately when its thread is already expanded;
            // otherwise the child count still needs to grow.
            if (parent.repliesLoaded) parent.replies.add(posted);
            parent.childrenTotal += 1;
          }
          parent.collapsed = false;
        }
      });
      if (parentId.isNotEmpty && follow) {
        _markThreadFollowing(parentId);
      }
      if (parent != null && !parent.repliesLoaded) {
        await _loadReplies(parent);
      }
      if (posted != null) {
        _revealPostedComment();
      } else {
        await _refreshComments();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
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

    final action = await showCommentActionsSheet(
      context: context,
      comment: comment,
      canReport: canReport,
      canBlock: canBlock,
      canCopyText: canCopyText,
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
      case 'follow':
        await _followThread(comment, true);
      case 'unfollow':
        await _followThread(comment, false);
      case 'report':
        await _reportComment(comment);
      case 'block':
        await _blockCommentUser(comment);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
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
                child: _body(),
              ),
            ),
            _composer(),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text('Comments (${widget.post.commentsCount})')),
      body: _content(),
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(
              children: [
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
                  onPressed: _send,
                  icon: const Icon(Icons.send),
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

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);
    if (_comments.isEmpty) {
      return const EmptyState(
        message: 'No comments yet. Be the first!',
        icon: Icons.mode_comment_outlined,
      );
    }

    final tiles = <Widget>[];
    final hideOffensive = context.select<AppState, bool>(
      (app) => app.settings.hideOffensiveComments,
    );
    for (final c in _comments) {
      tiles.add(
        CommentThread(
          comment: c,
          depth: 0,
          hideOffensive: hideOffensive,
          highlightCommentId: _postedId,
          highlightKey: _postedKey,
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
          onLoadReplies: (comment, more) => _loadReplies(comment, more: more),
          onShowActions: _showCommentActions,
          onRevealOffensive: (comment) =>
              setState(() => comment.offensiveRevealed = true),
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
    final list = ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: tiles,
    );
    // Pull-to-refresh would fight the viewer's swipe-down gesture, so the
    // embedded thread leaves refreshing to reopening the post.
    if (widget.embedded) return list;
    return RefreshIndicator(onRefresh: _load, child: list);
  }

  void _openUser(AppUser user) {
    if (!user.hasProfile) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ProfilePage(user: user)));
  }
}
