import 'package:http/http.dart' as http;

import 'api_endpoint.dart';

/// Android/desktop HTTP client. Browsers use session_client_web.dart instead.
class RallySessionClient extends http.BaseClient {
  RallySessionClient({http.Client? inner, Uri? apiBase})
      : _inner = inner ?? http.Client(),
        _apiBase = apiBase ?? Uri.parse(rallyApi);

  final http.Client _inner;
  final Uri _apiBase;
  String? _sessionId;
  int _generation = 0;

  bool _isApi(Uri uri) =>
      uri.scheme == _apiBase.scheme &&
      uri.host == _apiBase.host &&
      uri.port == _apiBase.port &&
      (uri.path == _apiBase.path ||
          uri.path.startsWith('${_apiBase.path}/'));

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_isApi(request.url)) {
      return _inner.send(request);
    }

    // Do not send a session cookie to a different host through a redirect.
    request.followRedirects = false;
    final login = request.method == 'POST' &&
        (request.url.path == '${_apiBase.path}/members/login' ||
            request.url.path == '${_apiBase.path}/members/social' ||
            request.url.path == '${_apiBase.path}/members/social/kakao' ||
            request.url.path == '${_apiBase.path}/members/social/naver' ||
            request.url.path == '${_apiBase.path}/members/social/google');
    final logout = request.method == 'POST' &&
        request.url.path == '${_apiBase.path}/members/logout';

    final previous = _sessionId;
    if (previous != null) {
      request.headers['Cookie'] = 'JSESSIONID=$previous';
    }
    if (login || logout) {
      _generation++;
      _sessionId = null;
    }
    final generation = _generation;
    final response = await _inner.send(request);

    if (!logout && generation == _generation) {
      final header = response.headers['set-cookie'];
      if (header != null) {
        final match = RegExp(r'(?:^|,\s*)JSESSIONID=([^;,\s]*)')
            .firstMatch(header);
        if (match != null) {
          final value = match.group(1)!;
          _sessionId = RegExp(r'^[A-Za-z0-9._~-]+$').hasMatch(value)
              ? value
              : null;
        }
      }
    }
    return response;
  }

  @override
  void close() {
    _generation++;
    _sessionId = null;
    _inner.close();
  }
}

// One shared client for password login, session-protected API requests and uploads.
final http.Client sessionClient = RallySessionClient();
