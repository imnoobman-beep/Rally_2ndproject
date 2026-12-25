import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart' show RallyScreen;
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/screens/login_screen.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/guest_group_api.dart';

void main() {
  testWidgets('guest uses the existing navigation and exits', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          homeBuilder: (_) => throw StateError('member area'),
          guestBuilder: (_) => const RallyScreen(guest: true),
        ),
      ),
    );
    await t.ensureVisible(find.text('게스트로 시작하기'));
    await t.tap(find.text('게스트로 시작하기'));
    await t.pumpAndSettle();
    expect(find.text('게스트'), findsOneWidget);
    for (final label in ['홈', '경기', '영상분석', '모임', '마이페이지']) {
      expect(find.text(label), findsWidgets);
    }
    for (final label in ['경기', '모임', '영상분석']) {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }
    expect(find.text('영상 선택'), findsOneWidget);
    await t.tap(find.byTooltip('로그인 화면으로 돌아가기'));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
  testWidgets('guest browses public groups and is asked to log in to apply', (
    t,
  ) async {
    final paths = <String>[];
    final post = {
      'id': 7,
      'title': '토요일 복식 파트너',
      'type': 'PARTNER',
      'startsAt': '2099-01-02T10:00:00Z',
      'location': '시민체육관',
      'capacity': 1,
      'description': '',
      'author': '스매시',
      'state': 'OPEN',
    };
    final api = GuestGroupApi(
      baseUrl: 'http://rally.test/api',
      client: MockClient((request) async {
        paths.add(request.url.path);
        final Object body = switch (request.url.pathSegments.last) {
          'recruitments' => [post],
          'activity' => {
            'post': post,
            'owner': false,
            'open': true,
            'remaining': 1,
            'myStatus': null,
            'canApply': false,
            'canCancel': false,
            'applicants': [],
          },
          _ => {'signedIn': false, 'saved': false},
        };
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GroupTab(api: api, forest: Colors.black, sand: Colors.white),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('로그인 후 이용할 수 있어요.'), findsOneWidget);
    await t.tap(find.text('모집'));
    await t.pumpAndSettle();
    expect(find.text('모집 글 작성'), findsNothing);
    await t.ensureVisible(find.text('토요일 복식 파트너'));
    await t.tap(find.text('토요일 복식 파트너'));
    await t.pumpAndSettle();
    expect(find.text('신청하려면 로그인해 주세요.'), findsOneWidget);
    expect(
      paths.where(
        (path) => path.contains('/mine') && !path.contains('favorites'),
      ),
      isEmpty,
    );
  });
  test(
    'guest cannot access member activity or apply for recruitment',
    () async {
      const api = GuestGroupApi();
      final unauthorized = isA<GroupRequestException>().having(
        (error) => error.statusCode,
        'statusCode',
        401,
      );
      await expectLater(api.mine(), throwsA(unauthorized));
      await expectLater(api.apply(1), throwsA(unauthorized));
    },
  );
}
