/// One choice in a 9GAG poll.
///
/// 9GAG post polls are mostly "simple" polls attached to an image: the image
/// carries the question, while the API supplies labels (for example `1`, `2`),
/// vote counts and state.
class PostPollOption {
  const PostPollOption({
    required this.index,
    required this.text,
    required this.votes,
    required this.percentage,
    this.isUserChoice = false,
  });

  /// Option index reported by 9GAG.
  final int index;
  final String text;
  final int votes;

  /// Percentage in the `0..100` range.
  final double percentage;
  final bool isUserChoice;

  PostPollOption copyWith({
    int? index,
    String? text,
    int? votes,
    double? percentage,
    bool? isUserChoice,
  }) {
    return PostPollOption(
      index: index ?? this.index,
      text: text ?? this.text,
      votes: votes ?? this.votes,
      percentage: percentage ?? this.percentage,
      isUserChoice: isUserChoice ?? this.isUserChoice,
    );
  }
}

/// Poll data embedded in a post (`polling` in the post JSON).
///
/// Two server shapes are supported:
///  * the nested shape carried by posts (`metrics` with count arrays), and
///  * the flat `ApiPoll` shape returned by `poll/results` and `poll/vote`.
class PostPoll {
  const PostPoll({
    required this.type,
    required this.options,
    required this.totalVotes,
    required this.userVotedOptionIndex,
    required this.isActive,
    required this.createdAt,
    required this.endsAt,
    required this.duration,
  });

  final String type;
  final List<PostPollOption> options;
  final int totalVotes;

  /// The option index returned by 9GAG, or `null` when the user has not voted.
  final int? userVotedOptionIndex;
  final bool isActive;

  /// Unix timestamps in seconds.
  final int createdAt;
  final int? endsAt;

  /// Configured poll duration in seconds, when provided.
  final int? duration;

  bool get hasVoted => userVotedOptionIndex != null;

  bool get isEnded => isEndedAt(DateTime.now());

  bool isEndedAt(DateTime now) {
    if (!isActive) return true;
    final end = endsAt;
    if (end != null && end > 0) {
      final nowMs = now.millisecondsSinceEpoch;
      if (nowMs >= end * 1000) return true;
    }
    return false;
  }

  /// Time left until [endsAt], or `null` when the poll has no deadline.
  Duration? remainingAt(DateTime now) {
    final end = endsAt;
    if (end == null || end <= 0) return null;
    final remainingMs = end * 1000 - now.millisecondsSinceEpoch;
    return remainingMs > 0
        ? Duration(milliseconds: remainingMs)
        : Duration.zero;
  }

  /// Total lifetime of the poll, used for the "Ended in …" footer.
  Duration? get totalDuration {
    final configured = duration;
    if (configured != null && configured > 0) {
      return Duration(seconds: configured);
    }
    final end = endsAt;
    if (end != null && end > 0 && createdAt > 0 && end > createdAt) {
      return Duration(seconds: end - createdAt);
    }
    return null;
  }

  /// Position in [options] of the option the user picked, if any.
  int? get selectedOptionPosition {
    if (userVotedOptionIndex == null) return null;
    for (var i = 0; i < options.length; i++) {
      if (options[i].isUserChoice) return i;
    }
    final byIndex = options.indexWhere((o) => o.index == userVotedOptionIndex);
    return byIndex >= 0 ? byIndex : null;
  }

  /// Position in [options] of the winning option. Ties keep the first option,
  /// matching the 9GAG app.
  int? get winningOptionPosition {
    if (options.isEmpty) return null;
    var best = 0;
    for (var i = 1; i < options.length; i++) {
      if (options[i].votes > options[best].votes) best = i;
    }
    return options[best].votes > 0 ? best : null;
  }

  /// Applies an optimistic vote for the option at [optionPosition] (0-based
  /// list position, as sent in the `option_index` form field).
  PostPoll withVoteAt(int optionPosition) {
    if (optionPosition < 0 ||
        optionPosition >= options.length ||
        userVotedOptionIndex != null) {
      return this;
    }
    final nextCounts = [for (final option in options) option.votes];
    nextCounts[optionPosition]++;
    final nextTotal = totalVotes + 1;
    final nextOptions = <PostPollOption>[];
    for (var i = 0; i < options.length; i++) {
      final votes = nextCounts[i];
      nextOptions.add(
        options[i].copyWith(
          votes: votes,
          percentage: nextTotal > 0 ? votes / nextTotal * 100.0 : 0.0,
          isUserChoice: i == optionPosition,
        ),
      );
    }
    return PostPoll(
      type: type,
      options: nextOptions,
      totalVotes: nextTotal,
      userVotedOptionIndex: options[optionPosition].index,
      isActive: isActive,
      createdAt: createdAt,
      endsAt: endsAt,
      duration: duration,
    );
  }

  /// Serialises back to the nested `polling` shape used on posts, so cached
  /// feeds and saved posts keep the latest local vote state.
  Map<String, dynamic> toJson() {
    final optionJson = [
      for (final option in options) {'type': 'text', 'display': option.text},
    ];
    return {
      'type': type.isEmpty ? 'simple' : type,
      'options': optionJson,
      if (duration != null) 'duration': duration,
      'metrics': {
        'options': optionJson,
        'counts': [for (final option in options) option.votes],
        'total_votes': totalVotes,
        'user_voted_option': userVotedOptionIndex,
        'is_active': isActive,
        if (duration != null) 'duration': duration,
        'created_at': createdAt,
        if (endsAt != null) 'ends_at': endsAt,
      },
    };
  }

  factory PostPoll.fromJson(Map<String, dynamic> json, {String? postId}) {
    final metrics = json['metrics'];
    if (metrics is Map) {
      return _fromNested(json, metrics.cast<String, dynamic>());
    }
    return _fromFlat(json, postId: postId);
  }

  static PostPoll _fromNested(
    Map<String, dynamic> polling,
    Map<String, dynamic> metrics,
  ) {
    final source = metrics['options'] is List
        ? metrics['options']
        : polling['options'];
    final rawOptions = source is List ? source : const [];
    final counts = <int>[];
    final rawCounts = metrics['counts'];
    if (rawCounts is List) {
      for (final value in rawCounts) {
        counts.add(_asInt(value) ?? 0);
      }
    }
    final totalVotes =
        _asInt(metrics['total_votes']) ??
        counts.fold<int>(0, (sum, value) => sum + value);
    final userVoted = _asInt(metrics['user_voted_option']);
    final createdAt =
        _asInt(metrics['created_at']) ?? _asInt(polling['created_at']) ?? 0;
    final endsAt = _asInt(metrics['ends_at']) ?? _asInt(polling['ends_at']);
    final duration = _asInt(metrics['duration']) ?? _asInt(polling['duration']);
    final type = polling['type']?.toString() ?? 'simple';

    final options = <PostPollOption>[];
    for (var i = 0; i < rawOptions.length; i++) {
      final raw = rawOptions[i];
      var index = i;
      var text = '${i + 1}';
      var votes = i < counts.length ? counts[i] : 0;
      double? providedPercentage;
      if (raw is Map) {
        final option = raw.cast<String, dynamic>();
        index = _asInt(option['index']) ?? i;
        text =
            option['display']?.toString() ?? option['text']?.toString() ?? text;
        votes = _asInt(option['votes']) ?? votes;
        providedPercentage = _asDouble(option['percentage']);
      } else if (raw != null) {
        text = raw.toString();
      }
      final percentage = totalVotes > 0
          ? votes / totalVotes * 100.0
          : (providedPercentage ?? 0.0);
      options.add(
        PostPollOption(
          index: index,
          text: text,
          votes: votes,
          percentage: percentage,
          isUserChoice: userVoted != null && userVoted == index,
        ),
      );
    }

    final isActive = _isPollActive(
      metrics['is_active'] ?? polling['is_active'],
      endsAt,
    );
    return PostPoll(
      type: type,
      options: options,
      totalVotes: totalVotes,
      userVotedOptionIndex: userVoted,
      isActive: isActive,
      createdAt: createdAt,
      endsAt: endsAt,
      duration: duration,
    );
  }

  static PostPoll _fromFlat(Map<String, dynamic> json, {String? postId}) {
    final rawOptions = json['options'] is List
        ? json['options'] as List
        : const [];
    final userVoted = _asInt(json['user_voted_option']);
    final createdAt = _asInt(json['created_at']) ?? 0;
    final endsAt = _asInt(json['ends_at']);
    final duration = _asInt(json['duration']);

    int? explicitTotal = _asInt(json['total_votes']);
    var sumVotes = 0;
    final parsed = <({int index, String text, int votes, double? pct})>[];
    for (var i = 0; i < rawOptions.length; i++) {
      final raw = rawOptions[i];
      var index = i;
      var text = '${i + 1}';
      var votes = 0;
      double? percentage;
      if (raw is Map) {
        final option = raw.cast<String, dynamic>();
        index = _asInt(option['index']) ?? i;
        text =
            option['text']?.toString() ?? option['display']?.toString() ?? text;
        votes = _asInt(option['votes']) ?? 0;
        percentage = _asDouble(option['percentage']);
      } else if (raw != null) {
        text = raw.toString();
      }
      sumVotes += votes;
      parsed.add((index: index, text: text, votes: votes, pct: percentage));
    }
    final totalVotes = explicitTotal ?? sumVotes;

    final options = <PostPollOption>[
      for (final option in parsed)
        PostPollOption(
          index: option.index,
          text: option.text,
          votes: option.votes,
          percentage: totalVotes > 0
              ? option.votes / totalVotes * 100.0
              : (option.pct ?? 0.0),
          isUserChoice: userVoted != null && userVoted == option.index,
        ),
    ];

    return PostPoll(
      type: json['type']?.toString() ?? 'simple',
      options: options,
      totalVotes: totalVotes,
      userVotedOptionIndex: userVoted,
      isActive: _isPollActive(json['is_active'], endsAt),
      createdAt: createdAt,
      endsAt: endsAt,
      duration: duration,
    );
  }

  static bool _isPollActive(dynamic rawValue, int? endsAt) {
    if (rawValue != null) return _asBool(rawValue, fallback: true);
    if (endsAt != null && endsAt > 0) {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return endsAt > now;
    }
    return true;
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static bool _asBool(dynamic value, {required bool fallback}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == '1' || normalized == 'true') return true;
      if (normalized == '0' || normalized == 'false') return false;
    }
    return fallback;
  }
}
