import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

void main() {
  final post = {
    'id': 1,
    'title': '토요일 복식 모집',
    'type': 'PARTNER',
    'startsAt': '2099-12-12T10:00:00Z',
    'location': '랠리 체육관',
    'capacity': 1,
    'description': '복식 한 자리 모집합니다.',
  };

  test('모집 글 등록은 기기 일시를 UTC로 전송하고 저장 결과를 읽는다', () async {
    final api = RecruitmentApi(
      baseUrl: 'http://localhost:8585/rally-mvc/api/',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/rally-mvc/api/groups/recruitments');
        final body = jsonDecode(utf8.decode(request.bodyBytes));
        expect(body['startsAt'], '2099-12-12T10:00:00.000Z');
        expect(body['title'], post['title']);
        return http.Response.bytes(utf8.encode(jsonEncode(post)), 201);
      }),
    );

    final saved = await api.create(
      title: '토요일 복식 모집',
      type: RecruitmentType.partner,
      startsAt: DateTime.parse('2099-12-12T19:00:00+09:00').toLocal(),
      location: '랠리 체육관',
      capacity: 1,
      description: '',
    );
    expect(saved.id, 1);
    expect(saved.location, '랠리 체육관');
  });

  testWidgets('모집 목록 재시도 후 관심 등록과 참가 신청을 할 수 있다', (tester) async {
    var listCalls = 0;
    var saved = false;
    final api = RecruitmentApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/clubs/mine')) {
          return http.Response('[]', 200);
        }
        if (request.url.path.endsWith('/mine/favorites/RECRUITMENT/1')) {
          if (request.method == 'PUT') {
            saved = (jsonDecode(request.body) as Map)['saved'] == true;
          }
          return http.Response(
            jsonEncode({'signedIn': true, 'saved': saved}),
            200,
          );
        }
        if (request.url.path.endsWith('/recruitments/1/activity') ||
            request.url.path.endsWith('/recruitments/1/applications')) {
          final applied = request.method == 'POST';
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'post': post,
                'owner': false,
                'open': true,
                'remaining': 1,
                'myStatus': applied ? 'PENDING' : null,
                'canApply': !applied,
                'canCancel': applied,
                'applicants': [],
              }),
            ),
            200,
          );
        }
        expect(request.url.path, endsWith('/recruitments'));
        if (++listCalls == 1) return http.Response('', 503);
        return http.Response.bytes(utf8.encode(jsonEncode([post])), 200);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              GroupTab(forest: Colors.green, sand: Colors.white, api: api),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('모집'));
    await tester.pumpAndSettle();
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.text('아직 등록된 모집 글이 없습니다.'), findsNothing);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('토요일 복식 모집'));
    await tester.pumpAndSettle();

    expect(find.text('복식 한 자리 모집합니다.'), findsOneWidget);
    await tester.tap(find.byTooltip('관심 등록'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('관심 해제'), findsOneWidget);
    await tester.tap(find.text('참가 신청'));
    await tester.pumpAndSettle();
    expect(find.text('승인 대기'), findsOneWidget);
  });
}
