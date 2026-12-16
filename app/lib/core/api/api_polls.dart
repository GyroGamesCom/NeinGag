part of 'api.dart';

mixin ApiPolls on ApiBase {
  /// Latest poll results (`GET /v2/poll/results?entryId=<postId>`).
  Future<PostPoll?> pollResults(String postId) async {
    final data = await _get('poll/results', query: {'entryId': postId});
    return _pollFromResponse(data, postId);
  }

  /// Votes for the option at [optionIndex] on the poll attached to [postId].
  ///
  /// Mirrors the original app: `POST /v2/poll/vote` with form fields
  /// `entryId` and `option_index`. A 409 ("Already voted") falls back to
  /// fetching the current poll results.
  Future<PostPoll?> votePoll(String postId, int optionIndex) async {
    Map<String, dynamic> data;
    try {
      data = await _post('poll/vote', {
        'entryId': postId,
        'option_index': optionIndex,
      });
    } on ApiException catch (e) {
      final message = e.message.toLowerCase();
      if (e.statusCode == 409 || message.contains('already voted')) {
        return pollResults(postId);
      }
      rethrow;
    }
    final poll = _pollFromResponse(data, postId);
    if (poll != null) return poll;
    return pollResults(postId);
  }

  PostPoll? _pollFromResponse(Map<String, dynamic> data, String postId) {
    final raw = data['poll'];
    if (raw is Map) {
      return PostPoll.fromJson(raw.cast<String, dynamic>(), postId: postId);
    }
    if (data.containsKey('options') || data.containsKey('total_votes')) {
      return PostPoll.fromJson(data, postId: postId);
    }
    return null;
  }
}
