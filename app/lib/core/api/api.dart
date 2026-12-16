import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/api_models.dart';
import '../../models/models.dart';
import '../social_auth.dart';
import '../log.dart';
import 'api_exception.dart';

part 'api_auth.dart';
part 'api_feeds.dart';
part 'api_comments.dart';
part 'api_posts.dart';
part 'api_polls.dart';
part 'api_users.dart';
part 'api_push.dart';

List<String> _stringList(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final value in raw)
      if (value is String && value.trim().isNotEmpty) value.trim(),
  ];
}

abstract class ApiBase {
  static const appId = 'com.ninegag.android.app';
  static const appVersion = '80300700';
  static const commentAppId = 'a_dd8f2b7d304a10edaf6f29517ea0ca4100a43d1b';
  static const entryTypes = 'gag,article,poll,video';
  static const _base = 'https://api.9gag.com/v2/';

  final SharedPreferences prefs;
  static const _channel = MethodChannel('neingag/api');
  final http.Client _fallback = IOClient();

  String? token;
  int tokenExpiry = 0;
  AppUser? user;
  String commentAuth = '';
  String notiAuth = '';

  /// Numeric login method id used by the original app:
  /// 1 = 9GAG, 2 = Facebook, 3 = email (converted to 1), 4 = Google,
  /// 7 = Apple, 0 = guest.
  int loginMethod = 0;

  Future<bool>? _renewing;

  /// Bumped whenever the active login is replaced (login, renewal, account
  /// switch or logout). Responses that started under another session use it to
  /// avoid overwriting the new account's cached profile.
  int _sessionVersion = 0;

  ApiBase(this.prefs) {
    token = prefs.getString('token');
    tokenExpiry = prefs.getInt('token_expiry') ?? 0;
    commentAuth = prefs.getString('comment_auth') ?? '';
    notiAuth = prefs.getString('noti_auth') ?? '';
    loginMethod = prefs.getInt('login_method') ?? 0;
    final rawUser = prefs.getString('user');
    if (rawUser != null) {
      try {
        user = AppUser.fromJson(jsonDecode(rawUser) as Map<String, dynamic>);
      } catch (e) {
        logError('Discarding corrupt cached user: $e');
      }
    }
    if (loginMethod == 0 && isLoggedIn) {
      // Sessions created before login_method was persisted can be recovered
      // from the linked social ids in the cached profile.
      if (user!.appleUserId.isNotEmpty) {
        loginMethod = 7;
      } else if (user!.googleUserId.isNotEmpty) {
        loginMethod = 4;
      } else if (user!.facebookUserId.isNotEmpty) {
        loginMethod = 2;
      } else {
        loginMethod = 1;
      }
    }
  }

  bool get isLoggedIn => user != null && !user!.isGuest;

  /// The 9GAG API expects the MD5 hex digest of the password for classic
  /// `loginMethod/9gag/loginName` logins. The original app hashes the password
  /// on the client before building the auth request.
  static String md5Hex(String value) =>
      md5.convert(utf8.encode(value)).toString();

  /// Hash used for email sign-up, exactly as built by the original app:
  /// SHA1(email + fullName + password + "9GAG-EMAIL-SIGNUP").
  static String emailSignupHash(
    String email,
    String fullName,
    String password,
  ) => sha1
      .convert(utf8.encode('$email$fullName${password}9GAG-EMAIL-SIGNUP'))
      .toString();

  String get deviceUuid {
    final existing = prefs.getString('device_uuid');
    if (existing != null && existing.isNotEmpty) return existing;
    final rnd = Random.secure();
    String hex(int n) =>
        List.generate(n, (_) => rnd.nextInt(16).toRadixString(16)).join();
    final uuid = '${hex(8)}-${hex(4)}-${hex(4)}-${hex(4)}-${hex(12)}';
    final value = 'v6-${DateTime.now().millisecondsSinceEpoch}-$uuid';
    prefs.setString('device_uuid', value);
    return value;
  }

  Map<String, String> _headers({bool withToken = true}) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final uuid = deviceUuid;
    final signature = sha1
        .convert(utf8.encode('*${ts}_._$appId._.${uuid}9GAG'))
        .toString();
    return {
      '9GAG-TIMESTAMP': '$ts',
      '9GAG-APP_ID': appId,
      '9GAG-DEVICE_UUID': uuid,
      '9GAG-REQUEST-SIGNATURE': signature,
      '9GAG-API_VERSION': '1',
      'X-Package-ID': appId,
      'X-Package-Version': appVersion,
      'X-Device-UUID': uuid,
      '9GAG-DEVICE_TYPE': 'android',
      '9GAG-CONSENT_ANALYTICS': '0',
      'Accept': 'application/json',
      'User-Agent': '9GAG/$appVersion (Android 14)',
      if (withToken && token != null && token!.isNotEmpty)
        '9GAG-9GAG_TOKEN': token!,
    };
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final uri = Uri.parse(_base).resolve(path);
    if (query == null || query.isEmpty) return uri;
    final qp = <String, String>{};
    query.forEach((k, v) {
      if (v != null) qp[k] = '$v';
    });
    return uri.replace(queryParameters: qp);
  }

  Future<Map<String, dynamic>> _send(http.Request request) async {
    int statusCode = 0;
    String responseBody = '';
    if (Platform.isAndroid) {
      // OkHttp requires a non-null body for POST, even when the form is empty
      // (for example the notification "mark all read" request).
      final body = request.method == 'POST'
          ? utf8.decode(request.bodyBytes)
          : request.bodyBytes.isEmpty
          ? null
          : utf8.decode(request.bodyBytes);
      final headers = Map<String, String>.from(request.headers)
        ..remove('content-type')
        ..remove('Content-Type')
        ..remove('content-length');
      final contentType =
          request.headers['content-type'] ?? request.headers['Content-Type'];
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'request',
        {
          'method': request.method,
          'url': request.url.toString(),
          'headers': headers,
          'body': body,
          'contentType': contentType,
        },
      );
      statusCode = (result?['status'] as num?)?.toInt() ?? 0;
      responseBody = result?['body']?.toString() ?? '';
    } else {
      // Bound both receiving the response headers and reading the body. On
      // iOS a stalled body stream otherwise leaves the request open forever,
      // which keeps feed pagination spinning on its loader.
      final response = await _fallback
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 30));
      statusCode = response.statusCode;
      responseBody = utf8.decode(response.bodyBytes);
    }
    return _decodeResponse(statusCode, responseBody);
  }

  Map<String, dynamic> _decodeResponse(int statusCode, String responseBody) {
    dynamic body;
    try {
      body = jsonDecode(responseBody);
    } catch (_) {
      throw ApiException('Invalid response ($statusCode)', statusCode);
    }
    if (body is! Map) {
      throw ApiException('Unexpected response ($statusCode)', statusCode);
    }
    final map = body.cast<String, dynamic>();
    final meta = (map['meta'] as Map?)?.cast<String, dynamic>();
    final status = meta?['status']?.toString();
    if (statusCode >= 400 || status == 'Failure') {
      throw ApiException(
        meta?['errorMessage']?.toString() ?? 'Request failed ($statusCode)',
        statusCode,
      );
    }
    final data = map['data'];
    if (data is Map) return data.cast<String, dynamic>();
    return map;
  }

  /// Runs [send] and renews the user token once on a 401.
  ///
  /// Auth endpoints pass `retryOnUnauthorized: false` because they are the
  /// calls that create or renew the token in the first place.
  Future<Map<String, dynamic>> _withAuthRetry(
    Future<Map<String, dynamic>> Function() send, {
    bool retryOnUnauthorized = true,
  }) async {
    try {
      return await send();
    } on ApiException catch (error) {
      if (!retryOnUnauthorized ||
          error.statusCode != 401 ||
          token == null ||
          token!.isEmpty) {
        rethrow;
      }
      if (!await _tryRenew()) rethrow;
      return send();
    }
  }

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, dynamic>? query,
    String? absoluteUrl,
    bool retryOnUnauthorized = true,
  }) {
    Future<Map<String, dynamic>> send() {
      final request = http.Request(
        'GET',
        absoluteUrl == null ? _uri(path, query) : Uri.parse(absoluteUrl),
      );
      request.headers.addAll(_headers());
      return _send(request);
    }

    return _withAuthRetry(send, retryOnUnauthorized: retryOnUnauthorized);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> form, {
    String? absoluteUrl,
    bool withToken = true,
    bool retryOnUnauthorized = true,
  }) {
    Future<Map<String, dynamic>> send() {
      final request = http.Request(
        'POST',
        absoluteUrl == null ? _uri(path) : Uri.parse(absoluteUrl),
      );
      request.headers.addAll(_headers(withToken: withToken));
      request.bodyFields = form.map((k, v) => MapEntry(k, '$v'));
      return _send(request);
    }

    return _withAuthRetry(
      send,
      retryOnUnauthorized: retryOnUnauthorized && withToken,
    );
  }

  Future<Map<String, dynamic>> _delete(
    String path,
    Map<String, dynamic> query,
  ) {
    Future<Map<String, dynamic>> send() {
      final request = http.Request('DELETE', _uri(path, query));
      request.headers.addAll(_headers());
      return _send(request);
    }

    return _withAuthRetry(send);
  }

  /// Sends one `multipart/form-data` request. On Android the file is streamed
  /// by OkHttp through the native bridge (dart:io requests are rejected by
  /// 9GAG's edge); other platforms use the regular [IOClient].
  Future<Map<String, dynamic>> _multipart(
    String path, {
    String? absoluteUrl,
    required Map<String, String> fields,
    required String fileField,
    required File file,
    required String filename,
    required String contentType,
  }) async {
    final uri = absoluteUrl == null ? _uri(path) : Uri.parse(absoluteUrl);
    if (Platform.isAndroid) {
      final headers = Map<String, String>.from(_headers())
        ..remove('Content-Type')
        ..remove('content-type')
        ..remove('Content-Length')
        ..remove('content-length');
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'upload',
        {
          'url': uri.toString(),
          'headers': headers,
          'fields': fields,
          'fileField': fileField,
          'filePath': file.path,
          'fileName': filename,
          'contentType': contentType,
        },
      );
      if (result == null) throw ApiException('Upload failed');
      final statusCode = (result['status'] as num?)?.toInt() ?? 0;
      return _decodeResponse(statusCode, result['body']?.toString() ?? '');
    }

    final request = http.MultipartRequest('POST', uri);
    request.headers.addAll(_headers());
    request.fields.addAll(fields);
    request.files.add(
      await http.MultipartFile.fromPath(
        fileField,
        file.path,
        filename: filename,
        contentType: MediaType.parse(contentType),
      ),
    );
    final streamed = await _fallback
        .send(request)
        .timeout(const Duration(minutes: 5));
    final response = await http.Response.fromStream(streamed);
    return _decodeResponse(
      response.statusCode,
      utf8.decode(response.bodyBytes),
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body, {
    bool retryOnUnauthorized = true,
  }) {
    Future<Map<String, dynamic>> send() {
      final request = http.Request('POST', _uri(path));
      request.headers.addAll(_headers());
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
      return _send(request);
    }

    return _withAuthRetry(send, retryOnUnauthorized: retryOnUnauthorized);
  }

  Future<void> _storeSession(AuthSession session, {int? loginMethod}) async {
    _sessionVersion++;
    token = session.token;
    tokenExpiry = session.expiry;
    user = session.user ?? user;
    commentAuth = session.commentAuth;
    notiAuth = session.notiAuth;
    if (loginMethod != null) this.loginMethod = loginMethod;
    await prefs.setString('token', session.token);
    await prefs.setInt('token_expiry', session.expiry);
    await prefs.setInt('login_method', this.loginMethod);
    await _setOrRemove('comment_auth', session.commentAuth);
    await _setOrRemove('noti_auth', session.notiAuth);
    if (session.user != null) {
      await prefs.setString('user', jsonEncode(session.user!.toJson()));
    }
  }

  Future<void> _setOrRemove(String key, String value) async {
    if (value.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  /// The login currently in use, including the cached profile.
  AuthSession? get activeSession {
    final currentToken = token;
    if (currentToken == null || currentToken.isEmpty) return null;
    return AuthSession(
      token: currentToken,
      expiry: tokenExpiry,
      user: user,
      commentAuth: commentAuth,
      notiAuth: notiAuth,
    );
  }

  /// Replaces the active login with a session saved by the account switcher.
  ///
  /// Every credential is overwritten (or cleared) in one pass so no token,
  /// auth hash or cached profile from the previous account leaks into the next
  /// one.
  Future<void> activateSession(
    AuthSession session, {
    required int loginMethod,
  }) async {
    _sessionVersion++;
    token = session.token;
    tokenExpiry = session.expiry;
    user = session.user;
    commentAuth = session.commentAuth;
    notiAuth = session.notiAuth;
    this.loginMethod = loginMethod;
    await prefs.setString('token', session.token);
    await prefs.setInt('token_expiry', session.expiry);
    await prefs.setInt('login_method', loginMethod);
    await _setOrRemove('comment_auth', session.commentAuth);
    await _setOrRemove('noti_auth', session.notiAuth);
    final currentUser = session.user;
    if (currentUser == null) {
      await prefs.remove('user');
    } else {
      await prefs.setString('user', jsonEncode(currentUser.toJson()));
    }
  }

  /// Completes when an in-flight token renewal has finished.
  ///
  /// The account switcher waits for it before replacing the active session, so
  /// a renewal that started for the old account cannot overwrite the new one.
  Future<void> get renewalIdle async => _renewing;

  AuthSession _sessionFrom(
    Map<String, dynamic> data, {
    AppUser? fallbackUser,
    String fallbackCommentAuth = '',
    String fallbackNotiAuth = '',
  }) {
    final userJson = (data['user'] as Map?)?.cast<String, dynamic>();
    final comment = (data['commentAuth'] as Map?)?.cast<String, dynamic>();
    final noti = (data['noti'] as Map?)?.cast<String, dynamic>();
    final expiry = (data['tokenExpiry'] as num?)?.toInt() ?? 0;
    return AuthSession(
      token: data['userToken']?.toString() ?? '',
      expiry: expiry > 0
          ? expiry
          : DateTime.now().millisecondsSinceEpoch ~/ 1000 +
                ((data['secondsTillExpiry'] as num?)?.toInt() ?? 0),
      user: userJson == null ? fallbackUser : AppUser.fromJson(userJson),
      commentAuth: comment?['authHash']?.toString() ?? fallbackCommentAuth,
      notiAuth: noti?['readStateParams']?.toString() ?? fallbackNotiAuth,
    );
  }

  Future<bool> _tryRenew() {
    final existing = _renewing;
    if (existing != null) return existing;
    final future = _renew();
    _renewing = future;
    return future.whenComplete(() => _renewing = null);
  }

  Future<bool> _renew() async {
    if (token == null || token!.isEmpty) return false;
    try {
      final request = http.Request(
        'POST',
        _uri('user-token/loginMethod/renew'),
      );
      request.headers.addAll(_headers());
      final data = await _send(request);
      final session = _sessionFrom(
        data,
        fallbackUser: user,
        fallbackCommentAuth: commentAuth,
        fallbackNotiAuth: notiAuth,
      );
      if (session.token.isEmpty) return false;
      await _storeSession(session);
      return true;
    } catch (e) {
      logError('Failed to restore session: $e');
      return false;
    }
  }

  Future<AuthSession> guestToken() async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final data = await _get('guest-token', retryOnUnauthorized: false);
        final session = _sessionFrom(
          data,
          fallbackUser: const AppUser(loginName: 'guest'),
        );
        await _storeSession(session, loginMethod: 0);
        return session;
      } catch (e) {
        lastError = e;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    throw lastError ?? ApiException('Guest login failed');
  }

  Future<void> logout() async {
    _sessionVersion++;
    token = null;
    user = null;
    commentAuth = '';
    notiAuth = '';
    tokenExpiry = 0;
    loginMethod = 0;
    await prefs.remove('token');
    await prefs.remove('user');
    await prefs.remove('token_expiry');
    await prefs.remove('login_method');
    await prefs.remove('comment_auth');
    await prefs.remove('noti_auth');
  }

  Future<AuthSession> ensureSession() async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (token != null && token!.isNotEmpty && tokenExpiry > now + 60) {
      return AuthSession(
        token: token!,
        expiry: tokenExpiry,
        user: user,
        commentAuth: commentAuth,
        notiAuth: notiAuth,
      );
    }
    if (isLoggedIn) {
      for (var attempt = 0; attempt < 3; attempt++) {
        if (await _tryRenew()) {
          return AuthSession(
            token: token!,
            expiry: tokenExpiry,
            user: user,
            commentAuth: commentAuth,
            notiAuth: notiAuth,
          );
        }
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
      await logout();
    }
    return guestToken();
  }
}

/// 9GAG API client. Endpoint groups live in per-domain mixins
/// (`ApiAuth`, `ApiFeeds`, …) in the sibling part files.
class Api extends ApiBase
    with ApiAuth, ApiFeeds, ApiComments, ApiPosts, ApiPolls, ApiUsers, ApiPush {
  Api(super.prefs);

  // Dart does not inherit statics, so the hash helpers are re-exposed here to
  // keep the public `Api.md5Hex` / `Api.emailSignupHash` call sites working.
  static String md5Hex(String value) => ApiBase.md5Hex(value);
  static String emailSignupHash(
    String email,
    String fullName,
    String password,
  ) => ApiBase.emailSignupHash(email, fullName, password);
}
