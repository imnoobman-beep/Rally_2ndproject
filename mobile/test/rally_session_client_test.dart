import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/services/session_client.dart';

void main() {
  final base = Uri.parse('http://127.0.0.1:8080/rally-mvc/api');

  test('login session is reused for multipart upload and cleared on logout',
      () async {
    var uploads = 0;
    final inner = MockClient((request) async {
      if (request.url.path.endsWith('/members/login')) {
        return http.Response('{"success":true}', 200, headers: {
          'set-cookie': 'JSESSIONID=test-session; Path=/rally-mvc; HttpOnly',
        });
      }
      if (request.url.host != base.host) {
        expect(request.headers['cookie'], isNull);
        return http.Response('', 200);
      }
      if (request.url.path.endsWith('/members/logout')) {
        expect(request.headers['cookie'], 'JSESSIONID=test-session');
        return http.Response('', 200);
      }
      if (request.method == 'POST') {
        uploads++;
        expect(request.headers['cookie'], 'JSESSIONID=test-session');
        return http.Response('{"videoId":"video-1"}', 202);
      }
      expect(request.headers['cookie'], isNull);
      return http.Response('', 401);
    });
    final client = RallySessionClient(inner: inner, apiBase: base);
    addTearDown(client.close);

    await client.post(Uri.parse('$base/members/login'));
    final upload = http.MultipartRequest('POST', Uri.parse('$base/analyses'))
      ..fields['title'] = 'test.mp4'
      ..files.add(http.MultipartFile.fromBytes('file', [1, 2, 3],
          filename: 'test.mp4'));
    final uploaded = await client.send(upload);
    expect(uploaded.statusCode, 202);
    await uploaded.stream.drain<void>();
    expect(uploads, 1);

    await client.get(Uri.parse('https://example.com/api/analyses'));
    await client.post(Uri.parse('$base/members/logout'));
    final afterLogout = await client.get(Uri.parse('$base/analyses'));
    expect(afterLogout.statusCode, 401);
  });
}
