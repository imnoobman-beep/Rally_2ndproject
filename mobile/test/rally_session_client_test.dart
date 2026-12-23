import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/services/session_client.dart';

void main() {
  final base = Uri.parse('http://127.0.0.1:8080/rally-mvc/api');

  test(
    'late response cannot replace the session established by a new login',
    () async {
      final pending = Completer<http.Response>();
      final started = Completer<void>();
      final client = RallySessionClient(
        apiBase: base,
        inner: MockClient((request) async {
          if (request.url.path.endsWith('/old-request')) {
            started.complete();
            return pending.future;
          }
          if (request.url.path.endsWith('/members/login')) {
            return http.Response(
              '{}',
              200,
              headers: {
                'set-cookie': 'JSESSIONID=new-session; Path=/rally-mvc',
              },
            );
          }
          expect(request.headers['cookie'], 'JSESSIONID=new-session');
          return http.Response('{}', 200);
        }),
      );
      addTearDown(client.close);
      final old = client.get(Uri.parse('$base/old-request'));
      await started.future;
      await client.post(Uri.parse('$base/members/login'));
      pending.complete(
        http.Response(
          '{}',
          200,
          headers: {'set-cookie': 'JSESSIONID=old-session; Path=/rally-mvc'},
        ),
      );
      await old;
      await client.get(Uri.parse('$base/groups/clubs/mine'));
    },
  );

  test('late response cannot resurrect a session after logout', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    final client = RallySessionClient(
      apiBase: base,
      inner: MockClient((request) async {
        if (request.url.path.endsWith('/members/login')) {
          return http.Response(
            '{}',
            200,
            headers: {'set-cookie': 'JSESSIONID=old-session; Path=/rally-mvc'},
          );
        }
        if (request.url.path.endsWith('/old-request')) {
          started.complete();
          return pending.future;
        }
        if (request.url.path.endsWith('/members/logout')) {
          expect(request.headers['cookie'], 'JSESSIONID=old-session');
          return http.Response('{}', 200);
        }
        expect(request.headers['cookie'], isNull);
        return http.Response('{}', 401);
      }),
    );
    addTearDown(client.close);
    await client.post(Uri.parse('$base/members/login'));
    final old = client.get(Uri.parse('$base/old-request'));
    await started.future;
    await client.post(Uri.parse('$base/members/logout'));
    pending.complete(
      http.Response(
        '{}',
        200,
        headers: {'set-cookie': 'JSESSIONID=old-session; Path=/rally-mvc'},
      ),
    );
    await old;
    expect(
      (await client.get(Uri.parse('$base/groups/clubs/mine'))).statusCode,
      401,
    );
  });

  test('cookie Secure, Path and Max-Age restrictions are preserved', () async {
    final client = RallySessionClient(
      apiBase: base,
      inner: MockClient((request) async {
        if (request.url.path.endsWith('/members/login')) {
          return http.Response(
            '{}',
            200,
            headers: {
              'set-cookie':
                  'JSESSIONID=secure-session; Secure; Path=/rally-mvc',
            },
          );
        }
        if (request.url.path.endsWith('/set-path')) {
          return http.Response(
            '{}',
            200,
            headers: {
              'set-cookie':
                  'JSESSIONID=path-session; Path=/rally-mvc/api/groups',
            },
          );
        }
        if (request.url.path.endsWith('/expire')) {
          expect(request.headers['cookie'], 'JSESSIONID=path-session');
          return http.Response(
            '{}',
            200,
            headers: {
              'set-cookie': 'JSESSIONID=path-session; Max-Age=0; Path=/rally-mvc/api/groups',
            },
          );
        }
        if (request.url.path.endsWith('/groups/mine')) {
          expect(request.headers['cookie'], isNull);
        } else if (request.url.path.endsWith('/groups/clubs')) {
          expect(request.headers['cookie'], 'JSESSIONID=path-session');
        } else {
          expect(request.headers['cookie'], isNull);
        }
        return http.Response('{}', 200);
      }),
    );
    addTearDown(client.close);
    await client.post(Uri.parse('$base/members/login'));
    await client.get(Uri.parse('$base/groups/mine'));
    await client.get(Uri.parse('$base/set-path'));
    await client.get(Uri.parse('$base/analyses'));
    await client.get(Uri.parse('$base/groups/clubs'));
    await client.get(Uri.parse('$base/groups/expire'));
    await client.get(Uri.parse('$base/groups/mine'));
  });

  test(
    'verified Kakao login supplies a session for protected requests',
    () async {
      final inner = MockClient((request) async {
        if (request.url.path.endsWith('/members/social/kakao')) {
          expect(request.body, '{"accessToken":"demo-token"}');
          return http.Response(
            '{"success":true}',
            200,
            headers: {'set-cookie': 'JSESSIONID=kakao-session; HttpOnly'},
          );
        }
        expect(request.headers['cookie'], 'JSESSIONID=kakao-session');
        return http.Response('[]', 200);
      });
      final client = RallySessionClient(inner: inner, apiBase: base);
      addTearDown(client.close);
      await client.post(
        Uri.parse('$base/members/social/kakao'),
        body: '{"accessToken":"demo-token"}',
      );
      expect((await client.get(Uri.parse('$base/analyses'))).statusCode, 200);
    },
  );

  for (final provider in ['naver', 'google']) {
    test('$provider token login replaces the previous session', () async {
      final inner = MockClient((request) async {
        if (request.url.path.endsWith('/members/login')) {
          return http.Response(
            '{"success":true}',
            200,
            headers: {'set-cookie': 'JSESSIONID=old-session; HttpOnly'},
          );
        }
        if (request.url.path.endsWith('/members/social/$provider')) {
          expect(request.headers['cookie'], 'JSESSIONID=old-session');
          return http.Response(
            '{"success":true}',
            200,
            headers: {'set-cookie': 'JSESSIONID=$provider-session; HttpOnly'},
          );
        }
        expect(request.headers['cookie'], 'JSESSIONID=$provider-session');
        return http.Response('[]', 200);
      });
      final client = RallySessionClient(inner: inner, apiBase: base);
      addTearDown(client.close);
      await client.post(Uri.parse('$base/members/login'));
      await client.post(Uri.parse('$base/members/social/$provider'));
      expect((await client.get(Uri.parse('$base/analyses'))).statusCode, 200);
    });
  }

  test(
    'login session is reused for multipart upload and cleared on logout',
    () async {
      var uploads = 0;
      final inner = MockClient((request) async {
        if (request.url.path.endsWith('/members/login')) {
          return http.Response(
            '{"success":true}',
            200,
            headers: {
              'set-cookie':
                  'JSESSIONID=test-session; Path=/rally-mvc; HttpOnly',
            },
          );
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
        ..files.add(
          http.MultipartFile.fromBytes('file', [1, 2, 3], filename: 'test.mp4'),
        );
      final uploaded = await client.send(upload);
      expect(uploaded.statusCode, 202);
      await uploaded.stream.drain<void>();
      expect(uploads, 1);

      await client.get(Uri.parse('https://example.com/api/analyses'));
      await client.post(Uri.parse('$base/members/logout'));
      final afterLogout = await client.get(Uri.parse('$base/analyses'));
      expect(afterLogout.statusCode, 401);
    },
  );
}
