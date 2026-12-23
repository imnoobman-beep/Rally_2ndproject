import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_board_screen.dart';
import 'package:rally_mobile/screens/club_event_detail.dart';
import 'package:rally_mobile/screens/club_schedule_calendar.dart';
import 'package:rally_mobile/services/club_board_api.dart';
import 'package:rally_mobile/services/club_community_api.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/proximity/club_proximity_api.dart';

http.Response jsonResponse(Object value) => http.Response.bytes(
  utf8.encode(jsonEncode(value)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> eventJson(
  DateTime start, {
  DateTime? end,
  bool attending = false,
}) => {
  'id': 7,
  'title': '토요 모임',
  'startsAt': start.toUtc().toIso8601String(),
  'endsAt': end?.toUtc().toIso8601String(),
  'deadline': start.toUtc().toIso8601String(),
  'venue': '랠리 체육관',
  'attendees': attending ? 2 : 1,
  'attending': attending,
  'capacity': 8,
  'fee': 3000,
  'type': 'REGULAR',
  'participants': ['회원 A'],
};

Map<String, Object?> community(
  Map<String, Object?> event, {
  String membership = 'OWNER',
}) => {
  'signedIn': true,
  'membership': membership,
  'requests': [],
  'notices': [],
  'members': ['운영자 A'],
  'events': [event],
  'memberProfiles': [
    {'name': '운영자 A', 'owner': true},
  ],
};

final pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQABpfZFQAAAAABJRU5ErkJggg==',
);

Map<String, Object?> boardPost({String? image}) => {
  'id': 3,
  'category': 'GENERAL',
  'title': '활동 사진',
  'body': '오늘 모임 후기',
  'author': '회원 A',
  'createdAt': '2026-12-01T10:00:00Z',
  'canEdit': true,
  'canDelete': true,
  'hasImage': image != null,
  'imageBase64': image,
};

void main() {
  test('시작·종료 경계 및 레거시 종료 미등록 구분', () {
    final start = DateTime(2026, 12, 25, 10);
    final end = start.add(const Duration(hours: 2));
    final event = ClubEvent.fromJson(eventJson(start, end: end));
    expect(
      event.statusAt(start.subtract(const Duration(milliseconds: 1))),
      ClubEventStatus.upcoming,
    );
    expect(event.statusAt(start), ClubEventStatus.inProgress);
    expect(event.statusAt(end), ClubEventStatus.ended);
    expect(
      ClubEvent.fromJson(eventJson(start)).statusAt(end),
      ClubEventStatus.unknownEnd,
    );
    expect(event.canChangeAttendance(start), isFalse);
  });

  testWidgets('월 달력은 일정 수를 표시하고 날짜 선택을 전달한다', (tester) async {
    final day = DateTime(2026, 12, 25);
    DateTime? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClubScheduleCalendar(
            month: day,
            events: [ClubEvent.fromJson(eventJson(day))],
            selected: null,
            onMonth: (_) {},
            onDay: (day) => selected = day,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-25')));
    expect(selected, day);
    expect(find.text('1건'), findsOneWidget);
  });

  testWidgets('일정 상세에서 참석·수정 제출하고 권한을 재확인한다', (tester) async {
    tester.view.physicalSize = const Size(440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final start = DateTime.now().add(const Duration(days: 2));
    final end = start.add(const Duration(hours: 2));
    var current = eventJson(start, end: end);
    var role = 'OWNER';
    Map<String, dynamic>? updated;
    final api = ClubCommunityApi(
      GroupClient(
        client: MockClient((request) async {
          if (request.method == 'PUT' &&
              request.url.path.endsWith('/events/7/attendance')) {
            expect(jsonDecode(request.body), {'attending': true});
            current = eventJson(start, end: end, attending: true);
          } else if (request.method == 'PUT' &&
              request.url.path.endsWith('/events/7')) {
            updated = jsonDecode(request.body) as Map<String, dynamic>;
            current = {...current, 'title': updated!['title']};
          }
          return jsonResponse(community(current, membership: role));
        }),
      ),
      1,
    );
    await tester.pumpWidget(
      MaterialApp(home: ClubEventDetailScreen(api: api, eventId: 7)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('참석 신청'));
    await tester.pumpAndSettle();
    expect(find.text('참석 취소'), findsOneWidget);
    await tester.tap(find.text('일정 수정'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField, '제목');
    await tester.enterText(field, '수정 모임');
    await tester.ensureVisible(find.text('저장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(updated?['title'], '수정 모임');
    expect(DateTime.parse(updated!['endsAt'] as String), end.toUtc());
    expect(find.text('수정 모임'), findsOneWidget);
    role = 'NONE';
    await tester.tap(find.byTooltip('일정 새로고침'));
    await tester.pumpAndSettle();
    expect(find.text('동호회 회원만 일정을 확인할 수 있습니다.'), findsOneWidget);
    expect(find.text('일정 수정'), findsNothing);
  });

  test('첨부 API는 유지, 변경, 삭제를 구분하며 목록 호환성을 유지한다', () async {
    final bodies = <Map<String, dynamic>>[];
    final encoded = base64Encode(pixel);
    final api = ClubBoardApi(
      GroupClient(
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return jsonResponse({
            'post': boardPost(image: encoded),
            'comments': [],
          });
        }),
      ),
      1,
    );
    final result = await api.save(BoardCategory.general, '제목', '내용', id: 3);
    expect(result.post.imageBytes, pixel);
    await api.save(
      BoardCategory.general,
      '제목',
      '내용',
      image: Uint8List.fromList(pixel),
      updateImage: true,
    );
    await api.save(BoardCategory.general, '제목', '내용', id: 3, updateImage: true);
    expect(bodies[0].containsKey('imageBase64'), isFalse);
    expect(bodies[1]['imageBase64'], encoded);
    expect(bodies[2].containsKey('imageBase64'), isTrue);
    expect(bodies[2]['imageBase64'], isNull);
  });

  testWidgets('게시글 상세는 첨부 이미지를 표시한다', (tester) async {
    final api = ClubBoardApi(
      GroupClient(
        client: MockClient(
          (_) async => jsonResponse({
            'post': boardPost(image: base64Encode(pixel)),
            'comments': [],
          }),
        ),
      ),
      1,
    );
    await tester.pumpWidget(
      MaterialApp(home: ClubBoardPostScreen(api: api, id: 3)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('일정 날짜 활동 조회는 BLE 시작 없이 해당 날짜 기록을 집계한다', (tester) async {
    final day = DateTime(2026, 12, 23);
    final start = day.add(const Duration(hours: 10)).millisecondsSinceEpoch;
    final calls = <http.Request>[];
    final api = ClubProximityApi(
      GroupClient(
        client: MockClient((request) async {
          calls.add(request);
          return jsonResponse({
            'records': [
              {
                'id': 1,
                'peerKey': 'a',
                'peerName': '회원 A',
                'startedAtMs': start,
                'endedAtMs': start + 60000,
              },
              {
                'id': 2,
                'peerKey': 'a',
                'peerName': '회원 A',
                'startedAtMs': start + 30000,
                'endedAtMs': start + 90000,
              },
            ],
            'observations': {'matched': 2, 'unmatched': 0},
          });
        }),
      ),
      1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ClubActivityDayScreen(api: api, initialDay: day),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls.single.method, 'GET');
    expect(calls.single.url.path, endsWith('/proximity/history/summary'));
    expect(
      calls.single.url.queryParameters['fromMs'],
      '${day.millisecondsSinceEpoch}',
    );
    expect(find.text('공동 기록 확인 1명'), findsOneWidget);
    expect(find.textContaining('1분 30초'), findsOneWidget);
  });
}
