import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/cached_feed.dart';
import '../models/models.dart';
import 'log.dart';

/// The persistence contract for seen posts, feed caches, scroll offsets,
/// locally saved posts, blocked users and comment votes.
abstract interface class LocalDb {
  static final LocalDb instance = SqliteDb._();

  Future<void> addSeen(Post post);

  Future<Set<String>> seenIds();

  Future<List<Post>> recents({int limit = 60});

  Future<void> clearSeen();

  /// Stores the perceptual thumbnail hash for a seen post. Upserts by post id.
  Future<void> addSeenFingerprint(String postId, int hash, {int? seenAt});

  /// Hashes of seen posts, optionally limited to entries seen at or after
  /// [since] (milliseconds since epoch).
  Future<Set<int>> seenFingerprints({int? since});

  /// Removes fingerprints seen before [before] (milliseconds since epoch).
  Future<void> pruneSeenFingerprints({required int before});

  Future<void> saveFeed(
    String key,
    List<Post> posts,
    String? after,
    bool didEnd,
  );

  Future<CachedFeed?> loadFeed(String key);

  Future<void> saveScroll(String key, double offset);

  Future<double> loadScroll(String key);

  Future<void> saveLocal(Post post);

  Future<void> removeLocal(String postId);

  Future<bool> isLocalSaved(String postId);

  Future<List<Post>> localSaved();

  Future<void> blockUser(String accountId);

  Future<Set<String>> blockedUsers();

  Future<void> unblockUser(String accountId);

  /// Replaces the local block cache with the server's blocked-user list.
  Future<void> replaceBlockedUsers(Iterable<String> accountIds);

  /// The local comment vote cache: comment id -> -1 (down) or 1 (up).
  Future<Map<String, int>> commentVotes();

  /// Stores the user's vote for [commentId]. A zero vote clears the entry.
  Future<void> setCommentVote(String commentId, int vote);

  /// Post ids the user has upvoted or downvoted, persisted locally so the
  /// main feeds can keep hiding them across restarts.
  Future<Set<String>> votedPostIds();

  /// Stores the user's vote for [postId]. A zero vote clears the entry.
  Future<void> setPostVote(String postId, int vote);
}

class SqliteDb implements LocalDb {
  SqliteDb._();

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'mygag.db'),
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE seen_posts (
            post_id TEXT PRIMARY KEY,
            seen_at INTEGER NOT NULL,
            json TEXT NOT NULL
          )
        ''');
        await _createSeenFingerprints(db);
        await db.execute('''
          CREATE TABLE feed_cache (
            feed_key TEXT PRIMARY KEY,
            json TEXT NOT NULL,
            after TEXT,
            did_end INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE scroll_positions (
            feed_key TEXT PRIMARY KEY,
            offset REAL NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE local_saved (
            post_id TEXT PRIMARY KEY,
            json TEXT NOT NULL,
            saved_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE blocked_users (
            account_id TEXT PRIMARY KEY,
            blocked_at INTEGER NOT NULL
          )
        ''');
        await _createCommentVotes(db);
        await _createVotedPosts(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createCommentVotes(db);
        }
        if (oldVersion < 3) {
          await _createVotedPosts(db);
        }
        if (oldVersion < 4) {
          await _createSeenFingerprints(db);
        }
      },
    );
    return _db!;
  }

  static Future<void> _createCommentVotes(Database db) {
    return db.execute('''
      CREATE TABLE comment_votes (
        comment_id TEXT PRIMARY KEY,
        vote INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _createVotedPosts(Database db) {
    return db.execute('''
      CREATE TABLE voted_posts (
        post_id TEXT PRIMARY KEY,
        vote INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _createSeenFingerprints(Database db) async {
    await db.execute('''
      CREATE TABLE seen_fingerprints (
        post_id TEXT PRIMARY KEY,
        hash INTEGER NOT NULL,
        seen_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_seen_fingerprints_seen_at
      ON seen_fingerprints (seen_at)
    ''');
  }

  @override
  Future<void> addSeen(Post post) async {
    final d = await db;
    await d.insert('seen_posts', {
      'post_id': post.id,
      'seen_at': DateTime.now().millisecondsSinceEpoch,
      'json': jsonEncode(post.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Set<String>> seenIds() async {
    final d = await db;
    final rows = await d.query('seen_posts', columns: ['post_id']);
    return rows.map((r) => r['post_id'] as String).toSet();
  }

  @override
  Future<List<Post>> recents({int limit = 60}) async {
    final d = await db;
    final rows = await d.query(
      'seen_posts',
      orderBy: 'seen_at DESC',
      limit: limit,
    );
    return _decodePosts(rows.map((r) => r['json'] as String));
  }

  @override
  Future<void> clearSeen() async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('seen_posts');
      await txn.delete('seen_fingerprints');
    });
  }

  @override
  Future<void> addSeenFingerprint(
    String postId,
    int hash, {
    int? seenAt,
  }) async {
    if (postId.isEmpty) return;
    final d = await db;
    await d.insert('seen_fingerprints', {
      'post_id': postId,
      'hash': hash,
      'seen_at': seenAt ?? DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Set<int>> seenFingerprints({int? since}) async {
    final d = await db;
    final rows = await d.query(
      'seen_fingerprints',
      columns: ['hash'],
      where: since == null ? null : 'seen_at >= ?',
      whereArgs: since == null ? null : [since],
    );
    return {
      for (final row in rows)
        if (row['hash'] is num) (row['hash'] as num).toInt(),
    };
  }

  @override
  Future<void> pruneSeenFingerprints({required int before}) async {
    final d = await db;
    await d.delete(
      'seen_fingerprints',
      where: 'seen_at < ?',
      whereArgs: [before],
    );
  }

  @override
  Future<void> saveFeed(
    String key,
    List<Post> posts,
    String? after,
    bool didEnd,
  ) async {
    final d = await db;
    await d.insert('feed_cache', {
      'feed_key': key,
      'json': jsonEncode(posts.map((e) => e.toJson()).toList()),
      'after': after,
      'did_end': didEnd ? 1 : 0,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<CachedFeed?> loadFeed(String key) async {
    final d = await db;
    final rows = await d.query(
      'feed_cache',
      where: 'feed_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final posts = await _decodePosts([row['json'] as String]);
    return CachedFeed(
      posts: posts,
      after: row['after'] as String?,
      didEnd: (row['did_end'] as int? ?? 0) == 1,
      updatedAt: row['updated_at'] as int? ?? 0,
    );
  }

  @override
  Future<void> saveScroll(String key, double offset) async {
    final d = await db;
    await d.insert('scroll_positions', {
      'feed_key': key,
      'offset': offset,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<double> loadScroll(String key) async {
    final d = await db;
    final rows = await d.query(
      'scroll_positions',
      where: 'feed_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return (rows.first['offset'] as num?)?.toDouble() ?? 0;
  }

  @override
  Future<void> saveLocal(Post post) async {
    final d = await db;
    await d.insert('local_saved', {
      'post_id': post.id,
      'json': jsonEncode(post.toJson()),
      'saved_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> removeLocal(String postId) async {
    final d = await db;
    await d.delete('local_saved', where: 'post_id = ?', whereArgs: [postId]);
  }

  @override
  Future<bool> isLocalSaved(String postId) async {
    final d = await db;
    final rows = await d.query(
      'local_saved',
      where: 'post_id = ?',
      whereArgs: [postId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<List<Post>> localSaved() async {
    final d = await db;
    final rows = await d.query('local_saved', orderBy: 'saved_at DESC');
    return _decodePosts(rows.map((r) => r['json'] as String));
  }

  @override
  Future<void> blockUser(String accountId) async {
    final d = await db;
    await d.insert('blocked_users', {
      'account_id': accountId,
      'blocked_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Set<String>> blockedUsers() async {
    final d = await db;
    final rows = await d.query('blocked_users', columns: ['account_id']);
    return rows.map((r) => r['account_id'] as String).toSet();
  }

  @override
  Future<void> unblockUser(String accountId) async {
    final d = await db;
    await d.delete(
      'blocked_users',
      where: 'account_id = ?',
      whereArgs: [accountId],
    );
  }

  /// Replaces the local block cache with the server's blocked-user list.
  @override
  Future<void> replaceBlockedUsers(Iterable<String> accountIds) async {
    final d = await db;
    final batch = d.batch();
    batch.delete('blocked_users');
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final accountId in accountIds) {
      if (accountId.isEmpty) continue;
      batch.insert('blocked_users', {
        'account_id': accountId,
        'blocked_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// The local comment vote cache: comment id -> -1 (down) or 1 (up).
  @override
  Future<Map<String, int>> commentVotes() async {
    final d = await db;
    final rows = await d.query(
      'comment_votes',
      columns: ['comment_id', 'vote'],
    );
    return {
      for (final row in rows)
        row['comment_id'] as String: (row['vote'] as num).toInt(),
    };
  }

  /// Stores the user's vote for [commentId]. A zero vote clears the entry.
  @override
  Future<void> setCommentVote(String commentId, int vote) async {
    final d = await db;
    if (vote == 0) {
      await d.delete(
        'comment_votes',
        where: 'comment_id = ?',
        whereArgs: [commentId],
      );
      return;
    }
    await d.insert('comment_votes', {
      'comment_id': commentId,
      'vote': vote,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Set<String>> votedPostIds() async {
    final d = await db;
    final rows = await d.query('voted_posts', columns: ['post_id']);
    return rows.map((r) => r['post_id'] as String).toSet();
  }

  @override
  Future<void> setPostVote(String postId, int vote) async {
    if (postId.isEmpty) return;
    final d = await db;
    if (vote == 0) {
      await d.delete('voted_posts', where: 'post_id = ?', whereArgs: [postId]);
      return;
    }
    await d.insert('voted_posts', {
      'post_id': postId,
      'vote': vote,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Post>> _decodePosts(Iterable<String> raw) async {
    final out = <Post>[];
    for (final s in raw) {
      try {
        final decoded = jsonDecode(s);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              out.add(Post.fromJson(item.cast<String, dynamic>()));
            }
          }
        } else if (decoded is Map) {
          out.add(Post.fromJson(decoded.cast<String, dynamic>()));
        }
      } catch (e) {
        logError('Skipping corrupt cached post: $e');
      }
    }
    return out;
  }
}
