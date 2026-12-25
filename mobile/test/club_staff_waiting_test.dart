import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_detail.dart';
import 'package:rally_mobile/screens/recruitment_activity.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/member_level_api.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

http.Response _json(Object value) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), 200);

RecruitmentApi _api(MockClientHandler handler) => RecruitmentApi(
  client: MockClient(handler),
  baseUrl: 'http://rally.test/api',
);

class _Club {
  _Club({this.membership = 'OWNER', this.viewerStaff = false});
  final String membership;
  final bool viewerStaff;
  bool memberStaff = false;
  int waiting = 0;
  final writes = <String>[];

  late final api = _api((request) async {
    final path = request.url.path.split('/groups/').last;
    if (request.method != 'GET') {
      writes.add('${request.method} $path ${request.body}'.trim());
      if (path.endsWith('/staff')) {
        memberStaff = (jsonDecode(request.body) as Map)['staff'] == true;
      }
      if (path.endsWith('/waitlist')) {
        waiting = (jsonDecode(request.body) as Map)['waiting'] == true ? 2 : 0;
      }
    }
    if (path.contains('favorites')) {
      return _json({'signedIn': true, 'saved': false});
    }
    if (path == 'clubs/1') {
      return _json({
        'club': {
          'id': 1,
          'name': '랠리',
          'region': '서울',
          'venue': '체육관',
          'schedule': '토요일',
          'description': '',
          'membership': membership,
        },
        'manager': membership == 'OWNER',
        'recruitments': [],
      });
    }
    if (path.endsWith('/board')) return _json([]);
    if (path.endsWith('/finance')) {
      return _json({
        'manager': membership == 'OWNER',
        'month': '2099-01',
        'charges': [],
        'entries': [],
      });
    }
    return _json({
      'signedIn': true,
      'membership': membership,
      'staff': viewerStaff,
      'requests': membership == 'OWNER' || viewerStaff
          ? [
              {
                'id': 9,
                'name': '신청자',
                'message': '반가워요',
                'level': '지역 D · 구력 2년',
              },
            ]
          : [],
      'notices': [],
      'events': [
        {
          'id': 3,
          'title': '꽉 찬 모임',
          'startsAt': '2099-01-10T03:00:00Z',
          'deadline': '2099-01-09T03:00:00Z',
          'venue': '체육관',
          'attendees': 4,
          'capacity': 4,
          'attending': false,
          'waitlist': waiting,
          'waitingPosition': waiting,
        },
      ],
      'members': ['회장', '민수'],
      'memberProfiles': [
        {'name': '회장', 'owner': true, 'level': '전국 A'},
        {
          'name': '민수',
          'owner': false,
          'staff': memberStaff,
          'id': membership == 'OWNER' ? 12 : null,
        },
      ],
    });
  });

  Future<void> open(WidgetTester t, String section) async {
    await t.pumpWidget(
      MaterialApp(home: ClubDetailScreen(id: 1, recruitmentApi: api)),
    );
    await t.pumpAndSettle();
    await show(t, find.widgetWithText(ChoiceChip, section));
  }

  Future<void> show(WidgetTester t, Finder button) async {
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets('운영자가 운영진을 지정하고 해제한다', (t) async {
    final club = _Club();
    await club.open(t, '회원');
    expect(find.text('전국 A'), findsOneWidget);
    expect(find.text('운영진'), findsNothing);
    await club.show(t, find.byTooltip('운영진 지정'));
    await club.show(t, find.widgetWithText(FilledButton, '운영진 지정'));
    expect(find.text('운영진'), findsOneWidget);
    await club.show(t, find.byTooltip('운영진 해제'));
    await club.show(t, find.widgetWithText(FilledButton, '운영진 해제'));
    expect(club.writes, [
      'PUT clubs/1/memberships/12/staff {"staff":true}',
      'PUT clubs/1/memberships/12/staff {"staff":false}',
    ]);
  });

  testWidgets('운영진은 맡은 일만 보인다', (t) async {
    final club = _Club(membership: 'MEMBER', viewerStaff: true);
    await club.open(t, '운영 관리');
    expect(find.text('동호회 회원 · 운영진'), findsOneWidget);
    expect(find.text('지역 D · 구력 2년\n반가워요'), findsOneWidget);
    for (final hidden in [
      '회비·정산 및 장부',
      '모집 관리',
      '운영자 위임',
      '동호회 운영 종료',
      '동호회 정보 및 가입 조건',
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    await club.show(t, find.text('승인'));
    expect(club.writes.single, startsWith('PUT clubs/1/memberships/9 '));
    await club.show(t, find.widgetWithText(ChoiceChip, '회원'));
    expect(find.byTooltip('회원 자격 종료'), findsNothing);
    expect(find.byTooltip('운영진 지정'), findsNothing);
    await club.show(t, find.widgetWithText(ChoiceChip, '일정'));
    expect(find.text('일정 등록'), findsOneWidget);
    await club.show(t, find.text('꽉 찬 모임'));
    expect(find.text('일정 수정'), findsOneWidget);
    expect(find.text('게스트 모집'), findsNothing);
  });

  testWidgets('일반 회원은 운영 관리를 볼 수 없고 찬 일정에 대기한다', (t) async {
    final club = _Club(membership: 'MEMBER');
    await club.open(t, '일정');
    expect(find.widgetWithText(ChoiceChip, '운영 관리'), findsNothing);
    expect(find.text('일정 등록'), findsNothing);
    expect(find.text('정원 마감'), findsOneWidget);
    await club.show(t, find.text('대기 신청'));
    expect(find.text('대기 2번째'), findsOneWidget);
    expect(find.textContaining('4/4명 참석 · 대기 2명'), findsOneWidget);
    await club.show(t, find.text('꽉 찬 모임'));
    await club.show(t, find.text('대기 취소'));
    expect(find.text('정원 마감'), findsOneWidget);
    expect(club.writes, [
      'PUT clubs/1/events/3/waitlist {"waiting":true}',
      'PUT clubs/1/events/3/waitlist {"waiting":false}',
    ]);
  });

  testWidgets('정원이 찬 모집에 대기 신청한다', (t) async {
    String? status;
    final api = _api((request) async {
      if (request.url.path.contains('favorites')) {
        return _json({'signedIn': true, 'saved': false});
      }
      if (request.method == 'POST') status = 'PENDING';
      return _json({
        'post': {
          'id': 1,
          'title': '번개',
          'type': 'PICKUP',
          'startsAt': '2099-12-12T10:00:00Z',
          'location': '체육관',
          'capacity': 4,
          'approved': 4,
          'description': '',
          'state': 'FULL',
        },
        'owner': false,
        'open': false,
        'remaining': 0,
        'myStatus': status,
        'canApply': status == null,
        'canCancel': status != null,
        'applicants': [],
      });
    });
    await t.pumpWidget(
      MaterialApp(home: RecruitmentActivityScreen(api: api, id: 1)),
    );
    await t.pumpAndSettle();
    expect(find.text('참가 신청'), findsNothing);
    await t.tap(find.text('대기 신청'));
    await t.pumpAndSettle();
    expect(find.textContaining('대기 중'), findsOneWidget);
    expect(find.text('신청 취소'), findsOneWidget);
  });

  test('급수와 시작 연도를 마이페이지 값과 서로 바꾼다', () async {
    final level = MemberLevel.fromProfile({
      'localGrade': 'C',
      'nationalGrade': MemberLevel.unset,
      'playingSince': '2020',
    });
    expect(level.localGrade, 'C');
    expect(level.nationalGrade, isNull);
    expect(MemberLevel.fromProfile(level.toProfile()).sameAs(level), isTrue);
    expect(MemberLevel.fromProfile(const {}).isEmpty, isTrue);

    Object? sent;
    final saved = await MemberLevelApi(
      GroupClient(
        baseUrl: 'http://rally.test/api',
        client: MockClient((request) async {
          expect(request.url.path, '/api/groups/mine/level');
          sent = jsonDecode(request.body);
          return _json(sent!);
        }),
      ),
    ).save(level);
    expect(sent, {
      'localGrade': 'C',
      'nationalGrade': null,
      'playingSince': 2020,
    });
    expect(saved.sameAs(level), isTrue);
  });
}
