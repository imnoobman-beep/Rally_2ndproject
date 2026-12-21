import 'dart:io';

import 'package:http/http.dart' as http;

// Native HTTP clients do not maintain browser-style session cookies.
// Keep only JSESSIONID, scoped to the issuing origin and path.
final http.Client sessionClient = NativeSessionClient();

class NativeSessionClient extends http.BaseClient {
  NativeSessionClient({http.Client? client}) : _inner = client ?? http.Client();

  final http.Client _inner;
  final _cookies = <String, Cookie>{};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url;
    final cookie = _cookies[uri.origin];
    final path = cookie?.path ?? '/';
    // Only accept cookies from the requested origin, not redirect destinations.
    request.followRedirects = false;
    if (cookie != null &&
        (!cookie.secure || uri.scheme == 'https') &&
        (uri.path == path ||
            uri.path.startsWith(path.endsWith('/') ? path : '$path/'))) {
      request.headers['Cookie'] = 'JSESSIONID=${cookie.value}';
    }
    final response = await _inner.send(request);
    final setCookie = response.headers['set-cookie'];
    if (setCookie != null) {
      // Tomcat issues JSESSIONID; never store unrelated cookies.
      final match = RegExp(r'(?:^|,\s*)(JSESSIONID=[^,]*(?:, [^,]+ GMT)?)')
          .firstMatch(setCookie);
      if (match != null) {
        try {
          final next = Cookie.fromSetCookieValue(match.group(1)!);
          if (next.value.isEmpty ||
              (next.maxAge != null && next.maxAge! <= 0) ||
              (next.expires != null &&
                  next.expires!.isBefore(DateTime.now()))) {
            _cookies.remove(uri.origin);
          } else {
            _cookies[uri.origin] = next;
          }
        } on FormatException {
          // Ignore invalid cookies instead of attaching them to later requests.
        }
      }
    }
    if (request.method == 'POST' &&
        uri.path.endsWith('/members/logout') &&
        response.statusCode == 200) {
      _cookies.remove(uri.origin);
    }
    return response;
  }

  @override
  void close() {
    _cookies.clear();
    _inner.close();
  }
}
