import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/services/session_client.dart';

Future<void> main() async {
  var checks = 0;
  void check(bool condition, String label) {
    if (!condition) throw StateError(label);
    checks++;
  }

  final requests = <http.Request>[];
  final client = NativeSessionClient(
    client: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/members/login')) {
        return http.Response(
          '{}',
          200,
          headers: {
            'set-cookie':
                'JSESSIONID=server-session; Path=/rally-mvc; HttpOnly',
          },
        );
      }
      return http.Response('{}', 200);
    }),
  );
  const origin = 'http://localhost:8080';
  const base = '$origin/rally-mvc/api';
  try {
    await client.post(Uri.parse('$base/members/login'));
    check(requests.last.headers['cookie'] == null, 'First login has no cookie');
    await client.get(Uri.parse('$base/groups/clubs/mine'));
    check(
      requests.last.headers['cookie'] == 'JSESSIONID=server-session',
      'Same-origin club request carries session',
    );
    await client.get(Uri.parse('$origin/another-app'));
    check(
      requests.last.headers['cookie'] == null,
      'Session does not leave context path',
    );
    await client.get(Uri.parse('http://localhost:8081/rally-mvc/api/groups'));
    check(
      requests.last.headers['cookie'] == null,
      'Session does not leave originating port',
    );
    await client.get(Uri.parse('http://127.0.0.1:8080/rally-mvc/api/groups'));
    check(
      requests.last.headers['cookie'] == null,
      'Session does not leave originating host',
    );
    await client.post(Uri.parse('$base/members/logout'));
    check(
      requests.last.headers['cookie'] == 'JSESSIONID=server-session',
      'Logout invalidates current session',
    );
    await client.get(Uri.parse('$base/groups/clubs/mine'));
    check(
      requests.last.headers['cookie'] == null,
      'Logout clears native session',
    );
  } finally {
    client.close();
  }
  stdout.writeln('Native session checks passed: $checks');
}
