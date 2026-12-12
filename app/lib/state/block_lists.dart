import '../core/api/api.dart';
import '../core/log.dart';

/// Merges local block-list edits (titles, tags) with the signed-in account's
/// server lists. The local merge is always kept when the server is
/// unreachable, so blocking never silently fails for guests or offline users.
class BlockLists {
  BlockLists({required this.api});

  final Api api;

  /// Adds [values] to [local] and returns the complete merged list.
  ///
  /// When signed in, the merged set is uploaded through [pushServer] and the
  /// server's authoritative list is returned; if that upload fails the local
  /// merged set is returned, and if [fetchServer] itself fails the local
  /// merged set is returned. Guests get the local merged set.
  ///
  /// [entryOf] maps one raw input value to the stored entry (e.g. trimmed
  /// title), [keyOf] maps it to the dedup key (e.g. lowercased title). A
  /// value whose key is empty is skipped.
  Future<List<String>> addEntries({
    required List<String> local,
    required Iterable<String> values,
    required String Function(String raw) entryOf,
    required String Function(String raw) keyOf,
    required Future<List<String>> Function() fetchServer,
    required Future<List<String>> Function(List<String> merged) pushServer,
  }) async {
    final merged = <String>[...local];
    final keys = <String>{for (final value in merged) keyOf(value)}
      ..removeWhere((key) => key.isEmpty);
    for (final raw in values) {
      final key = keyOf(raw);
      if (key.isEmpty || !keys.add(key)) continue;
      merged.add(entryOf(raw));
    }
    if (!api.isLoggedIn) return merged;
    try {
      final server = await fetchServer();
      final all = <String>{...server, ...merged};
      try {
        return await pushServer(all.toList());
      } catch (e) {
        // Keep the local merged set when the upload fails.
        logError('Failed to upload blocked list, keeping local: $e');
        return all.toList();
      }
    } catch (e) {
      // Server list unavailable: keep the local change instead of replacing
      // the server list with an incomplete one.
      logError('Failed to refresh blocked list: $e');
      return merged;
    }
  }
}
