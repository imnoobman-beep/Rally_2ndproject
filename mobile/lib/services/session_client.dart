import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_endpoint.dart';

/// One credential-aware native client for the Rally API, including uploads.
/// Web builds use session_client_web.dart and the browser's cookie jar instead.
class RallySessionClient extends http.BaseClient {
  RallySessionClient({http.Client? inner, Uri? apiBase})
    : _inner = inner ?? http.Client(),
      _apiBase = apiBase ?? Uri.parse(rallyApi);

  final http.Client _inner;
  final Uri _apiBase;
  Cookie? _session;
  DateTime? _expiresAt;
  int _generation = 0;
  bool _authPending = false;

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

final http.Client sessionClient = RallySessionClient();
