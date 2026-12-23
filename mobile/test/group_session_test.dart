import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/services/session_client.dart';

void main() {
  test(
    'club session stays within its API origin/path and clears on logout',
    () async {
      final requests = <http.Request>[];
      const origin = 'http://localhost:8080';
      const base = '$origin/rally-mvc/api';
      final client = RallySessionClient(
        apiBase: Uri.parse(base),
        inner: MockClient((request) async {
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
      addTearDown(client.close);

      await client.post(Uri.parse('$base/members/login'));
      expect(requests.last.headers['cookie'], isNull);
      await client.get(Uri.parse('$base/groups/clubs/mine'));
      expect(requests.last.headers['cookie'], 'JSESSIONID=server-session');
      await client.get(Uri.parse('$origin/another-app'));
      expect(requests.last.headers['cookie'], isNull);
      await client.get(Uri.parse('http://localhost:8081/rally-mvc/api/groups'));
      expect(requests.last.headers['cookie'], isNull);
      await client.get(Uri.parse('http://127.0.0.1:8080/rally-mvc/api/groups'));
      expect(requests.last.headers['cookie'], isNull);
      await client.post(Uri.parse('$base/members/logout'));
      expect(requests.last.headers['cookie'], 'JSESSIONID=server-session');
      await client.get(Uri.parse('$base/groups/clubs/mine'));
      expect(requests.last.headers['cookie'], isNull);
    },
  );
}
