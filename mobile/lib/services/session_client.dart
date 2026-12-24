import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api_endpoint.dart';

/// Keeps the login session across app restarts.
abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String? value);
}

/// Stores the session cookie in the app's private directory, never a password.
class FileSessionStore implements SessionStore {
  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/rally_session.json');

  @override
  Future<String?> read() async {
    final file = await _file();
    return await file.exists() ? file.readAsString() : null;
  }

  @override
  Future<void> write(String? value) async {
    final file = await _file();
    if (value != null) {
      await file.writeAsString(value, flush: true);
    } else if (await file.exists()) {
      await file.delete();
    }
  }
}

/// One credential-aware native client for the Rally API, including uploads.
/// Web builds use session_client_web.dart and the browser's cookie jar instead.
class RallySessionClient extends http.BaseClient {
  RallySessionClient({http.Client? inner, Uri? apiBase, SessionStore? store})
    : _store = store,
      _inner = inner ?? http.Client(),
      _apiBase = apiBase ?? Uri.parse(rallyApi);

  final SessionStore? _store;
  final http.Client _inner;
  final Uri _apiBase;
  Cookie? _session;
  DateTime? _expiresAt;
  int _generation = 0;
  bool _authPending = false;
  String? _saved;
  Future<void> _saving = Future.value();

  /// Loads the previous session. The server decides whether it is still valid.
  Future<void> restore() async {
    final generation = _generation;
    try {
      final text = await _store?.read();
      if (text == null || generation != _generation || _session != null) return;
      _saved = text;
      final data = jsonDecode(text) as Map<String, dynamic>;
      final value = data['value'] as String;
      final expires = data['expires'] as String?;
      final expiresAt = expires == null ? null : DateTime.parse(expires);
      if (data['api'] != _apiBase.toString() ||
          !RegExp(r'^[A-Za-z0-9._~-]+$').hasMatch(value) ||
          _expired(expiresAt)) {
        return;
      }
      _session = Cookie('JSESSIONID', value)
        ..path = data['path'] as String?
        ..secure = data['secure'] == true;
      _expiresAt = expiresAt;
    } catch (_) {
      // An unreadable session file only means that the user logs in again.
    }
  }

  void _persist() {
    final store = _store;
    if (store == null) return;
    final session = _session;
    final text = session == null
        ? null
        : jsonEncode({
            'api': _apiBase.toString(),
            'value': session.value,
            'path': session.path,
            'secure': session.secure,
            'expires': _expiresAt?.toIso8601String(),
          });
    if (text == _saved) return;
    _saved = text;
    _saving = _saving.then((_) => store.write(text)).catchError((_) {});
  }

  String get _apiPath => _apiBase.path.endsWith('/')
      ? _apiBase.path.substring(0, _apiBase.path.length - 1)
      : _apiBase.path;

  bool _isApi(Uri uri) =>
      uri.scheme == _apiBase.scheme &&
      uri.host == _apiBase.host &&
      uri.port == _apiBase.port &&
      (uri.path == _apiPath || uri.path.startsWith('$_apiPath/'));

  void _clearSession() {
    _session = null;
    _expiresAt = null;
  }

  bool _expired(DateTime? expiresAt) =>
      expiresAt != null && !expiresAt.isAfter(DateTime.now());

  bool _matchesPath(String requestPath, String cookiePath) =>
      requestPath == cookiePath ||
      requestPath.startsWith(
        cookiePath.endsWith('/') ? cookiePath : '$cookiePath/',
      );

  void _readCookie(String? header) {
    if (header == null) return;
    final match = RegExp(r'(?:^|,\s*)(JSESSIONID=[^,]*(?:,\s*[^,]+ GMT)?)')
        .firstMatch(header);
    if (match == null) return;
    try {
      final cookie = Cookie.fromSetCookieValue(match.group(1)!);
      final maxAge = cookie.maxAge;
      final expiresAt = maxAge == null
          ? cookie.expires
          : DateTime.now().add(Duration(seconds: maxAge));
      if (!RegExp(r'^[A-Za-z0-9._~-]+$').hasMatch(cookie.value) ||
          _expired(expiresAt)) {
        _clearSession();
        return;
      }
      _session = cookie;
      _expiresAt = expiresAt;
    } on FormatException {
      // Never attach a malformed session cookie to subsequent requests.
      _clearSession();
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url;
    if (!_isApi(uri)) return _inner.send(request);

    // Keep the authentication cookie out of redirects and unrelated paths.
    request.followRedirects = false;
    final login =
        request.method == 'POST' &&
        (uri.path == '$_apiPath/members/login' ||
            uri.path == '$_apiPath/members/social' ||
            uri.path == '$_apiPath/members/social/kakao' ||
            uri.path == '$_apiPath/members/social/naver' ||
            uri.path == '$_apiPath/members/social/google');
    final logout =
        request.method == 'POST' && uri.path == '$_apiPath/members/logout';
    final authRequest = login || logout;

    if (_expired(_expiresAt)) _clearSession();
    final previous = _session;
    final previousExpiry = _expiresAt;
    if (previous != null &&
        (!previous.secure || uri.scheme == 'https') &&
        _matchesPath(uri.path, previous.path ?? '/')) {
      request.headers['Cookie'] = 'JSESSIONID=${previous.value}';
    }

    // The server must receive the old cookie to invalidate its old session.
    // Locally, start a new generation before any auth request can complete.
    if (authRequest) {
      _generation++;
      _authPending = true;
      _clearSession();
    }
    final generation = _generation;
    final startedDuringAuth = _authPending && !authRequest;

    void restoreFailedLogout() {
      if (logout && generation == _generation && !_expired(previousExpiry)) {
        _session = previous;
        _expiresAt = previousExpiry;
      }
    }

    try {
      final response = await _inner.send(request);
      if (generation == _generation) {
        if (logout) {
          // Keep a failed logout retryable, but never revive an older generation.
          if (response.statusCode != 200) restoreFailedLogout();
        } else if (!startedDuringAuth) {
          _readCookie(response.headers['set-cookie']);
        }
        if (!startedDuringAuth) _persist();
      }
      return response;
    } catch (_) {
      restoreFailedLogout();
      rethrow;
    } finally {
      if (authRequest && generation == _generation) _authPending = false;
    }
  }

  @override
  void close() {
    _generation++;
    _authPending = false;
    _clearSession();
    _inner.close();
  }
}

final _client = RallySessionClient(store: FileSessionStore());
final http.Client sessionClient = _client;

Future<void> restoreSessionCookie() => _client.restore();
