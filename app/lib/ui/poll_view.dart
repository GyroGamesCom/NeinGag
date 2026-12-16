import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/log.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// Interactive poll attached to a post, matching the 9GAG app:
///
///  * while the poll is active and the user has not voted, options are
///    tappable and no results are shown;
///  * after voting, or once the poll has ended, percentage bars and results
///    are shown, with the user's choice (or the winning option) highlighted;
///  * the footer shows the vote count and either the time left or, once
///    closed, the poll duration.
class PollView extends StatefulWidget {
  const PollView({super.key, required this.post, this.padding});

  final Post post;
  final EdgeInsetsGeometry? padding;

  @override
  State<PollView> createState() => _PollViewState();
}

class _PollViewState extends State<PollView> {
  bool _voting = false;
  bool _refreshStarted = false;
  int _refreshToken = 0;

  Post get _post => widget.post;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshResults());
  }

  /// Fetches the latest results for active polls once, while keeping the
  /// embedded poll data on screen as the immediate fallback.
  Future<void> _refreshResults() async {
    if (_refreshStarted || !mounted) return;
    _refreshStarted = true;
    final poll = _post.poll;
    if (poll == null || poll.isEnded) return;
    final app = context.read<AppState>();
    final token = ++_refreshToken;
    try {
      final fresh = await app.api.pollResults(_post.id);
      if (!mounted || fresh == null || token != _refreshToken || _voting) {
        return;
      }
      // Do not let a stale "not voted" response replace a local vote that was
      // just applied while the request was in flight.
      if (_post.poll?.hasVoted == true && !fresh.hasVoted) return;
      setState(() => _post.updatePoll(fresh));
    } catch (e) {
      // Refreshing is best-effort; the embedded metrics remain usable.
      logError('Failed to refresh poll ${_post.id}: $e');
    }
  }

  Future<void> _vote(int optionPosition) async {
    if (_voting) return;
    final poll = _post.poll;
    if (poll == null || poll.isEnded || poll.hasVoted) return;
    final app = context.read<AppState>();
    if (!app.isLoggedIn) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Log in to vote on polls')),
        );
      return;
    }
    final previous = poll;
    _refreshToken++;
    setState(() {
      _voting = true;
      _post.updatePoll(poll.withVoteAt(optionPosition));
    });
    try {
      final updated = await app.api.votePoll(_post.id, optionPosition);
      if (!mounted) return;
      setState(() {
        _voting = false;
        if (updated != null) _post.updatePoll(updated);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _voting = false;
        _post.updatePoll(previous);
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not vote: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final poll = _post.poll;
    if (poll == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final ended = poll.isEndedAt(now);
    final showResults = poll.hasVoted || ended;
    final selectedPosition = poll.selectedOptionPosition;
    final highlightedPosition =
        selectedPosition ??
        (ended && !poll.hasVoted ? poll.winningOptionPosition : null);
    final canVote = !ended && !poll.hasVoted && !_voting;
    final status = formatPollStatus(poll, now);
    final padding = widget.padding ?? const EdgeInsets.fromLTRB(14, 4, 14, 8);

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < poll.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _optionTile(
                scheme: scheme,
                option: poll.options[i],
                showResults: showResults,
                highlighted: highlightedPosition == i,
                enabled: canVote,
                onTap: canVote ? () => _vote(i) : null,
              ),
            ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                formatPollVoteCount(poll.totalVotes),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (status != null)
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: ended ? scheme.outline : scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _optionTile({
    required ColorScheme scheme,
    required PostPollOption option,
    required bool showResults,
    required bool highlighted,
    required bool enabled,
    required VoidCallback? onTap,
  }) {
    final fraction = (option.percentage.clamp(0.0, 100.0)) / 100.0;
    final borderColor = highlighted
        ? scheme.primary
        : scheme.outlineVariant.withValues(alpha: 0.75);
    final fillColor = highlighted
        ? scheme.primary.withValues(alpha: 0.14)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.55);
    final barColor = highlighted
        ? scheme.primary.withValues(alpha: 0.26)
        : scheme.primary.withValues(alpha: 0.12);

    return Material(
      color: fillColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: highlighted ? 1.4 : 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Stack(
            children: [
              if (showResults && fraction > 0)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: fraction,
                      heightFactor: 1,
                      child: ColoredBox(color: barColor),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        option.text,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (showResults) ...[
                      const SizedBox(width: 12),
                      Text(
                        '${option.percentage.floor().clamp(0, 100)}%',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: highlighted
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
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

/// Formats the vote total like the original app: `No votes`, `1 vote`,
/// `123 votes`, `1.2K votes`, `3.4M votes`.
String formatPollVoteCount(int count) {
  if (count <= 0) return 'No votes';
  if (count == 1) return '1 vote';
  if (count < 1000) return '$count votes';
  if (count < 1000000) {
    final value = count / 1000;
    final text = value == value.roundToDouble()
        ? '${value.round()}'
        : value.toStringAsFixed(1);
    return '${text}K votes';
  }
  final value = count / 1000000;
  final text = value == value.roundToDouble()
      ? '${value.round()}'
      : value.toStringAsFixed(1);
  return '${text}M votes';
}

/// Footer status text: `Ends in 2h 14m`, `Ended in 2d`, or `null` when the
/// poll has no deadline.
String? formatPollStatus(PostPoll poll, [DateTime? now]) {
  final current = now ?? DateTime.now();
  if (poll.isEndedAt(current)) {
    final duration = poll.totalDuration;
    if (duration == null) return 'Ended';
    return 'Ended in ${_formatPollDuration(duration)}';
  }
  final remaining = poll.remainingAt(current);
  if (remaining == null) return null;
  final minutes = remaining.inMinutes;
  if (minutes < 60) return 'Ends in ${minutes}m';
  if (minutes < 1440) {
    return 'Ends in ${minutes ~/ 60}h ${minutes % 60}m';
  }
  return 'Ends in ${minutes ~/ 1440}d ${(minutes % 1440) ~/ 60}h';
}

String _formatPollDuration(Duration duration) {
  final days = duration.inDays;
  final hours = duration.inHours % 24;
  final minutes = duration.inMinutes % 60;
  if (days > 0) {
    return hours > 0 ? '${days}d ${hours}h' : '${days}d';
  }
  if (hours > 0) {
    return minutes > 0 ? '${hours}h ${minutes}m' : '${hours}h';
  }
  if (minutes > 0) return '${minutes}m';
  return '${duration.inSeconds}s';
}
