import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_community_panel.dart';
import 'package:rally_mobile/services/club_community_api.dart';
import 'package:rally_mobile/services/group_client.dart';

void main() {
  testWidgets('가입 신청 후 승인되면 공지와 모임 참석을 이용할 수 있다', (tester) async {
    var membership = 'NONE';
    var attending = false;
    final api = ClubCommunityApi(
      GroupClient(
        demoActor: 'guest',
        client: MockClient((request) async {
          expect(request.headers['X-Rally-Demo-Actor'], 'guest');
          if (request.method == 'POST') {
            expect(request.url.path, endsWith('/clubs/1/memberships'));
            membership = 'PENDING';
          }
          if (request.method == 'PUT') {
            expect(request.url.path, endsWith('/clubs/1/events/2/attendance'));
            attending = (jsonDecode(request.body) as Map)['attending'] == true;
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'signedIn': true,
                'membership': membership,
                'requests': [],
                'notices': [
                  if (membership == 'MEMBER')
                    {'title': '이번 주 공지', 'body': '셔틀을 가져오세요.'},
                ],
                'events': [
                  if (membership == 'MEMBER')
                    {
                      'id': 2,
                      'title': '토요 모임',
                      'startsAt': '2099-12-12T10:00:00Z',
                      'venue': '랠리 체육관',
                      'attendees': attending ? 1 : 0,
                      'attending': attending,
                    },
                ],
              }),
            ),
            200,
          );
        }),
      ),
      1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [ClubCommunityPanel(api: api)]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('가입 신청'));
    await tester.pumpAndSettle();
    expect(find.text('가입 승인 대기'), findsOneWidget);
    expect(find.text('이번 주 공지'), findsNothing);

    membership = 'MEMBER';
    await tester.tap(find.byTooltip('동호회 활동 새로고침'));
    await tester.pumpAndSettle();
    expect(find.text('이번 주 공지'), findsOneWidget);

    await tester.tap(find.text('일정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('참석'));
    await tester.pumpAndSettle();
    expect(find.text('참석 취소'), findsOneWidget);
    expect(find.textContaining('1명 참석'), findsOneWidget);
  });
}
