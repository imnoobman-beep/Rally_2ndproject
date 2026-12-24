import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/services/session_client.dart';

class _MemoryStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? text) async => value = text;
}

void main() {
  final base = Uri.parse('https://example.test/rally-mvc/api');

  RallySessionClient open(
    _MemoryStore store,
    List<String?> cookies, {
    Uri? api,
    int status = 200,
  }) => RallySessionClient(
    apiBase: api ?? base,
    store: store,
    inner: MockClient((request) async {
      cookies.add(request.headers['cookie']);
      return http.Response(
        '{}',
        status,
        headers: request.url.path.endsWith('/login') && status == 200
            ? {'set-cookie': 'JSESSIONID=kept; Path=/rally-mvc; Secure; HttpOnly'}
            : {},
      );
    }),
  );

  Future<_MemoryStore> loggedIn() async {
    final store = _MemoryStore();
    await open(store, []).post(Uri.parse('$base/members/login'));
    await pumpEventQueue();
    return store;
  }

  test('login survives an app restart', () async {
    final store = await loggedIn();
    final cookies = <String?>[];
    final client = open(store, cookies);
    await client.restore();
    await client.get(Uri.parse('$base/members/me'));
    expect(cookies, ['JSESSIONID=kept']);
  });

  test('logout removes the saved login, a failed logout keeps it', () async {
    final store = await loggedIn();
    final failing = open(store, [], status: 500);
    await failing.restore();
    await failing.post(Uri.parse('$base/members/logout'));
    await pumpEventQueue();
    expect(store.value, isNotNull);

    final client = open(store, []);
    await client.restore();
    await client.post(Uri.parse('$base/members/logout'));
    await pumpEventQueue();
    expect(store.value, isNull);
  });

  test('a saved login is never sent to another server', () async {
    final store = await loggedIn();
    final other = Uri.parse('https://other.test/rally-mvc/api');
    final cookies = <String?>[];
    final client = open(store, cookies, api: other);
    await client.restore();
    await client.get(Uri.parse('$other/members/me'));
    expect(cookies, [null]);
  });

  test('a damaged session file is ignored', () async {
    final store = _MemoryStore()..value = '{broken';
    final cookies = <String?>[];
    final client = open(store, cookies);
    await client.restore();
    await client.get(Uri.parse('$base/members/me'));
    expect(cookies, [null]);
  });
}
