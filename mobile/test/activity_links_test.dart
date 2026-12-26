import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart' show RallyScreen;
import 'package:rally_mobile/screens/activity_history_screen.dart';
import 'package:rally_mobile/screens/activity_links_section.dart';
import 'package:rally_mobile/screens/analysis_tab.dart';
import 'package:rally_mobile/screens/club_checkin_screen.dart';
import 'package:rally_mobile/screens/club_event_detail.dart';
import 'package:rally_mobile/screens/group_my_activity.dart';
import 'package:rally_mobile/screens/group_partner_screen.dart';
import 'package:rally_mobile/screens/group_schedule.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/screens/group_venue_screen.dart';
import 'package:rally_mobile/screens/joint_activity_section.dart';
import 'package:rally_mobile/screens/login_screen.dart';
import 'package:rally_mobile/screens/match_tab.dart';
import 'package:rally_mobile/services/activity_link_api.dart';
import 'package:rally_mobile/services/auth_service.dart';
import 'package:rally_mobile/services/club_community_api.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/guest_group_api.dart';
import 'package:rally_mobile/services/match_api.dart';
import 'package:rally_mobile/services/match_score.dart';
import 'package:rally_mobile/services/rally_calendar.dart';
import 'package:rally_mobile/services/recruitment_api.dart';
import 'package:rally_mobile/widgets/home_calendar.dart';

const _base = 'http://rally.test/api';

http.Response _json(Object? value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status);

RecruitmentApi _api(MockClientHandler handler) =>
    RecruitmentApi(client: MockClient(handler), baseUrl: _base);

Map<String, Object?> _match(
  int id, {
  String host = '',
  bool joined = true,
  String type = '복식',
  int mine = 0,
  int other = 0,
  String date = '2026-01-02 19:00 ~ 21:00',
}) => {
  'id': id,
  'title': '경기 $id',
  'matchDate': date,
  'matchType': type,
  'locationName': '체육관',
  'locationAddress': '서울 1',
  'hostId': host,
  'joined': joined,
  'participantCount': type == '단식' ? 2 : 4,
  'status': 'COMPLETED',
  'myScore': mine,
  'opponentScore': other,
  'setScores': '',
  'scoreVersion': mine + other > 0 ? 1 : 0,
};

Map<String, Object?> _analysis({
  bool mine = false,
  bool aboutMe = false,
  bool shared = false,
  bool agreed = false,
  bool canOpen = false,
}) => {
  'id': 5,
  'title': '스매시 영상',
  'status': 'COMPLETED',
  'uploader': '민수',
  'subject': '지영',
  'activity': '정기모임',
  'videoId': mine ? 'video' : null,
  'mine': mine,
  'aboutMe': aboutMe,
  'shared': shared,
  'subjectAgreed': agreed,
  'canOpen': canOpen,
};

Map<String, Object?> _links({
  List<Object> matches = const [],
  List<Object> analyses = const [],
  Map<String, Object?>? review,
  bool participant = true,
}) => {
  'target': 'EVENT',
  'id': 7,
  'participant': participant,
  'canAddMatch': participant,
  'people': participant
      ? [
          {'key': 'k-me', 'name': '나', 'me': true},
          {'key': 'k-1', 'name': '지영', 'level': 'B조', 'nearby': true},
          {'key': 'k-2', 'name': '민수'},
        ]
      : [],
  'matches': matches,
  'analyses': analyses,
  'review': review ?? {'canWrite': false},
};

Map<String, Object?> _event(
  int id,
  DateTime start, {
  bool attending = true,
  bool cancelled = false,
  int? guestPost,
}) => {
  'id': id,
  'title': '일정 $id',
  'startsAt': start.toUtc().toIso8601String(),
  'venue': '체육관',
  'attendees': 2,
  'attending': attending,
  'cancelled': cancelled,
  'guestRecruitmentId': guestPost,
};

Map<String, Object?> _post(
  int id,
  DateTime start, {
  String type = 'PARTNER',
  int approved = 1,
  int? eventId,
}) => {
  'id': id,
  'title': '모집 $id',
  'type': type,
  'startsAt': start.toUtc().toIso8601String(),
  'location': '체육관',
  'capacity': 1,
  'description': '',
  'approved': approved,
  'eventId': eventId,
};

Map<String, Object?> _activity(Map<String, Object?> post, String? status) => {
  'post': post,
  'owner': status == null,
  'open': true,
  'remaining': 0,
  'myStatus': status,
  'canApply': false,
  'canCancel': false,
  'applicants': [],
};

Future<void> _pump(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(360, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: child));
  await t.pumpAndSettle();
}

Widget _section(GroupClient transport) => Scaffold(
  body: SingleChildScrollView(
    child: ActivityLinksSection(
      transport: transport,
      target: ActivityTarget.event,
      id: 7,
      plan: ActivityPlan(
        title: '정기모임',
        startsAt: DateTime(2026, 1, 2, 23),
        place: '체육관',
      ),
    ),
  ),
);

class _Calendar extends RallyCalendar {
  _Calendar({super.guest = false}) : super(memberId: 'me');
  final saved = <CalendarEntry>[];

  @override
  Future<void> load() async {}
  @override
  Future<void> loadAttendance() async {}
  @override
  Iterable<CalendarEntry> get entries => saved;
}

void main() {
  setUp(() => AuthService.currentUser = {'id': 'me', 'name': '나'});
  tearDown(() {
    AuthService.currentUser = null;
    MatchApi.testClient = null;
  });

  testWidgets('일정에서 확정 참가자와 경기를 등록하고 결과를 본다', (t) async {
    Map? sent;
    final api = _api((request) async {
      if (request.method == 'POST') {
        expect(request.url.path, '/api/groups/activities/EVENT/7/matches');
        sent = jsonDecode(request.body) as Map;
      }
      return _json(
        _links(
          matches: [
            if (sent != null)
              {
                'match': _match(3, host: 'me', mine: 21, other: 15),
                'players': ['나', '지영'],
                'host': true,
                'player': true,
                'createdHere': true,
                'otherDay': true,
              },
          ],
        ),
      );
    });
    await _pump(t, _section(api.transport));
    expect(find.text('연결된 경기가 없습니다.'), findsOneWidget);
    await t.tap(find.text('경기 등록'));
    await t.pumpAndSettle();
    // 나는 후보가 아니고, 근접 기록은 선택을 대신하지 않습니다.
    expect(find.byType(FilterChip), findsNWidgets(2));
    expect(find.text('지영 · B조 · 근접 기록'), findsOneWidget);
    await t.tap(find.text('경기 등록하기'));
    await t.pumpAndSettle();
    expect(sent, isNull);
    expect(find.text('함께 경기할 참가자를 골라 주세요.'), findsOneWidget);
    await t.tap(find.text('지영 · B조 · 근접 기록'));
    await t.pumpAndSettle();
    await t.tap(find.text('경기 등록하기'));
    await t.pumpAndSettle();
    expect(sent!['players'], ['k-1']);
    // 자정을 넘기지 않도록 종료 시간을 맞춥니다.
    expect(sent!['matchDate'], '2026-01-02 23:00 ~ 23:59');
    expect(sent!.containsKey('hostId'), isFalse);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.textContaining('21 : 15'), findsOneWidget);
    expect(find.textContaining('모임 날짜가 바뀌었습니다'), findsOneWidget);
  });

  testWidgets('등록 실패는 입력을 지우지 않고 안내한다', (t) async {
    final api = _api(
      (request) async => request.method == 'POST'
          ? _json({'message': '참가자가 바뀌었습니다. 다시 선택해 주세요.'}, 409)
          : _json(_links()),
    );
    await _pump(t, _section(api.transport));
    await t.tap(find.text('경기 등록'));
    await t.pumpAndSettle();
    await t.tap(find.text('민수'));
    await t.pumpAndSettle();
    await t.tap(find.text('경기 등록하기'));
    await t.pumpAndSettle();
    expect(find.text('참가자가 바뀌었습니다. 다시 선택해 주세요.'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('올린 사람은 공유를, 분석된 사람은 동의를 고른다', (t) async {
    final calls = <String>[];
    var analysis = _analysis(mine: true, canOpen: true);
    final api = _api((request) async {
      if (request.method == 'PUT') {
        calls.add('${request.url.path.split('/groups/').last} ${request.body}');
        analysis = {...analysis, 'shared': true};
      }
      return _json(_links(analyses: [analysis]));
    });
    await _pump(t, _section(api.transport));
    expect(find.textContaining('나만 볼 수 있음'), findsOneWidget);
    expect(find.textContaining('동의'), findsNothing);
    await t.tap(find.text('참가자에게 결과 공유'));
    await t.pumpAndSettle();
    expect(calls, ['analysis-links/5/sharing {"value":true}']);
    expect(find.textContaining('지영님의 동의를 기다리는 중'), findsOneWidget);

    analysis = _analysis(aboutMe: true);
    await t.pumpWidget(const SizedBox());
    await _pump(t, _section(api.transport));
    expect(find.text('참가자에게 결과 공유'), findsNothing);
    expect(find.byTooltip('영상 연결 해제'), findsNothing);
    await t.tap(find.text('내 분석을 다른 참가자에게 공유하는 데 동의'));
    await t.pumpAndSettle();
    expect(calls.last, 'analysis-links/5/agreement {"value":true}');
  });

  testWidgets('참가하지 않은 회원에게는 등록·연결·리뷰 작성이 없다', (t) async {
    final api = _api((_) async => _json(_links(participant: false)));
    await _pump(t, _section(api.transport));
    expect(find.text('경기 등록'), findsNothing);
    expect(find.text('영상 분석 연결'), findsNothing);
    expect(find.text('구장 리뷰 쓰기'), findsNothing);
  });

  testWidgets('출석이 확인된 참가자는 구장 리뷰를 쓴다', (t) async {
    Map? sent;
    final api = _api((request) async {
      if (request.method == 'POST') sent = jsonDecode(request.body) as Map;
      return _json(
        _links(
          review: sent == null
              ? {'canWrite': true}
              : {
                  'canWrite': false,
                  'mine': {
                    'id': 9,
                    'source': 'EVENT',
                    'author': '나',
                    'content': '바닥이 좋아요',
                    'createdAt': '2026-01-02T12:00:00Z',
                    'rating': 4,
                    'mine': true,
                  },
                },
        ),
      );
    });
    await _pump(t, _section(api.transport));
    await t.tap(find.text('구장 리뷰 쓰기'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('4점'));
    await t.enterText(find.byType(TextField), '바닥이 좋아요');
    await t.tap(find.text('리뷰 등록하기'));
    await t.pumpAndSettle();
    expect(sent, {'rating': 4, 'content': '바닥이 좋아요'});
    expect(find.textContaining('바닥이 좋아요'), findsOneWidget);
    expect(find.byTooltip('리뷰 삭제'), findsOneWidget);
  });

  testWidgets('비회원도 구장 정보를 보고, 이름만 있는 장소는 묻지 않는다', (t) async {
    final requests = <Uri>[];
    final api = GuestGroupApi(
      baseUrl: _base,
      client: MockClient((request) async {
        requests.add(request.url);
        return _json({
          'reviews': [
            {
              'source': 'MATCH',
              'author': '민수',
              'content': '주차가 편해요',
              'createdAt': '2026-01-02T12:00:00Z',
              'rating': 5,
            },
            {'source': 'EVENT', 'author': '지영', 'content': '좁아요', 'rating': 2},
          ],
          'clubs': [],
          'recruitments': [_post(4, DateTime(2099))],
        });
      }),
    );
    await _pump(
      t,
      GroupVenueScreen(
        api: api,
        place: const PlaceQuery(name: '체육관', address: '서울 1'),
      ),
    );
    expect(find.text('구장 리뷰 2개 · 평균 3.5점'), findsOneWidget);
    expect(find.text('모집 4'), findsOneWidget);
    expect(requests.single.queryParameters, {'name': '체육관', 'address': '서울 1'});

    await t.pumpWidget(const SizedBox());
    await _pump(
      t,
      GroupVenueScreen(
        api: api,
        place: const PlaceQuery(name: '체육관'),
      ),
    );
    expect(requests, hasLength(1));
    expect(find.textContaining('같은 구장인지 확인할 수 없습니다'), findsOneWidget);
    await expectLater(
      ActivityLinkApi(api.transport).history(),
      throwsA(isA<GroupRequestException>()),
    );
  });

  testWidgets('홈 달력은 확정된 모임만 한 번씩 보여 주고 상세를 연다', (t) async {
    final now = DateTime.now();
    var events = [
      _event(1, now, guestPost: 21),
      _event(2, now, attending: false),
      _event(3, now, cancelled: true),
    ];
    var failing = false;
    MatchApi.testClient = MockClient(
      (_) async => _json([_match(31, host: 'me', date: '2999-01-01')]),
    );
    final api = _api((request) async {
      if (failing) return _json({}, 500);
      final path = request.url.path.split('/groups/').last;
      return switch (path) {
        'clubs/mine/events' => _json([
          for (final event in events)
            {'clubId': 1, 'clubName': '동호회', 'event': event},
        ]),
        'recruitments/mine' => _json([
          _activity(_post(20, now), 'APPROVED'),
          _activity(_post(21, now, type: 'GUEST', eventId: 1), null),
          _activity(_post(22, now), 'PENDING'),
          _activity(_post(23, now, approved: 0), null),
        ]),
        'mine/match-links' => _json([
          {'matchId': 30, 'eventId': 1},
          {'matchId': 31, 'eventId': 99},
        ]),
        'clubs/mine' => _json([]),
        _ => _json({}, 404),
      };
    });
    final calendar = _Calendar()
      ..saved.addAll([
        for (final id in [30, 31])
          CalendarEntry(
            id: 'match:$id',
            kind: CalendarKind.hosted,
            day: now,
            title: '저장 경기 $id',
          ),
        CalendarEntry(
          id: 'match:32',
          kind: CalendarKind.joined,
          day: now.subtract(const Duration(days: 1)),
          title: '지난 경기 32',
        ),
        CalendarEntry(
          id: 'memo:1',
          kind: CalendarKind.memo,
          day: now,
          title: '내 메모',
        ),
      ]);
    addTearDown(calendar.dispose);
    await _pump(
      t,
      Scaffold(
        body: ListView(
          children: [GroupCalendarPanel(calendar: calendar, api: api)],
        ),
      ),
    );
    expect(find.text('일정 1'), findsOneWidget);
    expect(find.text('모집 20'), findsOneWidget);
    for (final hidden in ['일정 2', '일정 3', '모집 21', '모집 22', '모집 23']) {
      expect(find.text(hidden), findsNothing);
    }
    // 모임이 대신 보여 주는 경기만 숨기고 개인 기록은 지우지 않습니다.
    expect(find.text('저장 경기 30'), findsNothing);
    expect(find.text('저장 경기 31'), findsOneWidget);
    expect(find.text('내 메모'), findsOneWidget);
    expect(calendar.saved, hasLength(4));

    await t.tap(find.text('일정 1'));
    await t.pumpAndSettle();
    expect(find.byType(ClubEventDetailScreen), findsOneWidget);
    events = [_event(1, now, cancelled: true)];
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('일정 1'), findsNothing);
    // 모임과 함께 취소된 경기는 다시 나타나지 않습니다.
    expect(find.text('저장 경기 30'), findsNothing);
    expect(find.text('저장 경기 31'), findsOneWidget);
    expect(calendar.saved, hasLength(4));

    failing = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('모집 20'), findsNothing);
    expect(find.text('내 메모'), findsOneWidget);
    expect(find.text('모임 일정을 불러오지 못했어요. 다시 시도'), findsOneWidget);
  });

  testWidgets('비회원 홈 달력은 모임 서버를 부르지 않는다', (t) async {
    var requests = 0;
    final calendar = _Calendar(guest: true);
    addTearDown(calendar.dispose);
    await _pump(
      t,
      Scaffold(
        body: ListView(
          children: [
            GroupCalendarPanel(
              calendar: calendar,
              api: _api((_) async {
                requests++;
                return _json([]);
              }),
            ),
          ],
        ),
      ),
    );
    expect(requests, 0);
    expect(find.textContaining('모임 일정을 불러오지 못했어요'), findsNothing);
  });

  testWidgets('활동 이력은 참가, 출석, 경기, 공동 활동을 구분한다', (t) async {
    MatchApi.testClient = MockClient(
      (_) async => _json([
        _match(1, host: 'me', mine: 21, other: 10),
        _match(2, host: 'x', type: '단식', mine: 21, other: 10),
        _match(3, host: 'x', mine: 21, other: 10),
        _match(4, host: 'x', joined: false),
        _match(5, host: 'me', date: '2999-01-01 19:00 ~ 21:00')
          ..['status'] = 'SCHEDULED',
        _match(6, host: 'me'),
        _match(7, host: 'me')..['participantCount'] = 1,
      ]),
    );
    final api = _api(
      (_) async => _json({
        'clubs': [
          {'id': 1, 'name': '동호회', 'staff': true, 'events': 3, 'present': 2},
        ],
        'events': [
          {
            'id': 7,
            'clubId': 1,
            'clubName': '동호회',
            'title': '정기모임',
            'startsAt': '2026-01-02T10:00:00Z',
            'checkIn': 'UNMARKED',
          },
        ],
        'recruitments': [
          for (final (id, start) in [
            (1, '2026-01-02T10:00:00Z'),
            (2, '2999-01-02T10:00:00Z'),
          ])
            {
              'id': id,
              'title': '모집 $id',
              'startsAt': start,
              'type': 'PARTNER',
              'partners': ['지영'],
            },
        ],
        'companions': [
          {'name': '지영', 'days': 2, 'lastAtMs': 1767348000000},
        ],
        'matches': [
          {'matchId': 1, 'eventId': 7},
        ],
        'analyses': [_analysis(aboutMe: true)],
      }),
    );
    await _pump(t, ActivityHistoryScreen(memberId: 'me', api: api));
    expect(find.text('운영진 · 참가 3회 · 출석 확인 2회'), findsOneWidget);
    expect(find.textContaining('참가 확정 · 출석 미기록'), findsOneWidget);
    expect(find.text('모임 참가 확정 1회 · 출석 0회'), findsOneWidget);
    expect(find.text('모집·파트너 매칭 (1회)'), findsOneWidget);
    expect(find.textContaining('예정 · 파트너'), findsOneWidget);
    expect(find.text('경기 (4회)'), findsOneWidget);
    expect(find.text('승 1 · 패 1 · 승패 미확인 1 · 점수 미등록 1'), findsOneWidget);
    expect(find.textContaining('· 모임 경기'), findsOneWidget);
    expect(find.textContaining('10 : 21 · 패'), findsOneWidget);
    expect(find.textContaining('함께 운동한 날 2일'), findsOneWidget);
  });

  testWidgets('이전 파트너와 다시 매칭할 새 모집을 연다', (t) async {
    final api = _api(
      (_) async => _json({
        'preference': {'location': '', 'format': '', 'period': ''},
        'suggestions': [],
        'matches': [
          {
            'post': _post(1, DateTime(2026)),
            'partner': '지영',
            'daysTogether': 3,
          },
        ],
      }),
    );
    await _pump(t, GroupPartnerScreen(api: api));
    await t.tap(find.text('매칭 확정'));
    await t.pumpAndSettle();
    expect(find.text('매칭 상대 · 지영 · 함께 운동한 날 3일'), findsOneWidget);
    await t.tap(find.text('다시 매칭'));
    await t.pumpAndSettle();
    expect(find.text('파트너'), findsWidgets);
  });

  final companion = {
    'key': 'peer-key',
    'name': '태오',
    'level': 'C조',
    'days': 8,
    'totalMs': 3600000,
    'lastAtMs': DateTime(2026, 1, 2).millisecondsSinceEpoch,
    'clubs': ['클럽'],
    'matches': 5,
    'wins': 2,
    'losses': 1,
    'recruitmentId': 31,
  };

  testWidgets('함께 운동한 회원을 급수, 경기 기록과 함께 파트너로 추천한다', (t) async {
    final api = _api(
      (request) async => _json({
        'preference': {'location': '', 'format': '', 'period': ''},
        'suggestions': [],
        'matches': [],
        'companions': [companion],
      }),
    );
    await _pump(t, GroupPartnerScreen(api: api));
    await t.tap(find.text('함께한 회원'));
    await t.pumpAndSettle();
    expect(find.text('태오 · C조'), findsOneWidget);
    expect(find.textContaining('함께 운동한 날 8일'), findsOneWidget);
    expect(find.textContaining('경기 5회 (단식 2승 1패)'), findsOneWidget);
    expect(find.text('모집 중인 글 보기'), findsOneWidget);
    await t.tap(find.byTooltip('파트너 제안'));
    await t.pumpAndSettle();
    expect(find.text('파트너'), findsWidgets);
  });

  testWidgets('추천 영상은 경기와 분석 대상을 직접 골라야 연결된다', (t) async {
    final start = DateTime(2026, 1, 2, 19).millisecondsSinceEpoch;
    final requests = <String>[];
    Object? sent;
    Map<String, Object?> match(int id, bool linked) => {
      'id': id,
      'title': '경기 $id',
      'matchDate': '2026-01-02 19:10 ~ 19:40',
      'matchType': '단식',
      'linked': linked,
      'finished': true,
      'nearbyPlayers': ['태오'],
    };
    final api = _api((request) async {
      final path = request.url.path.split('/groups/').last;
      requests.add('${request.method} $path');
      if (path.startsWith('activities/MATCH/2')) {
        if (request.method == 'POST') sent = jsonDecode(request.body);
        return _json(_links()..addAll({'target': 'MATCH', 'id': 2}));
      }
      return _json({
        'days': 130,
        'count': 131,
        'totalMs': 130 * 3600000,
        'matches': 7,
        'companions': [companion],
        'sessions': [
          {
            // 계정 단위 기록에는 동호회가 없고, 일정이 자기 동호회를 가집니다.
            'clubId': null,
            'clubName': null,
            'startedAtMs': start,
            'endedAtMs': start + 3600000,
            'totalMs': 3600000,
            'people': [
              {
                'key': 'peer-key',
                'name': '태오',
                'totalMs': 3600000,
                'startedAtMs': start,
                'endedAtMs': start + 3600000,
                'first': true,
              },
            ],
            'events': [
              {'id': 5, 'clubId': 3, 'clubName': '클럽', 'title': '번개 모임'},
            ],
            'matches': [match(1, true), match(2, false)],
            'analyses': [],
            'videos': [
              {
                'videoId': 'video-1',
                'title': '내 영상',
                'status': 'COMPLETED',
                'uploadedAt': '2026-01-03T01:00:00Z',
              },
            ],
          },
        ],
        'unavailable': ['videos'],
      });
    });
    await _pump(t, JointActivityScreen(transport: api.transport));
    expect(find.text('같은 시간의 동호회 일정'), findsOneWidget);
    expect(find.textContaining('연결된 경기'), findsOneWidget);
    expect(find.textContaining('같은 시간의 내 경기'), findsOneWidget);
    expect(find.textContaining('이날 영상일 수 있어요'), findsOneWidget);
    // 가까이 있던 회원을 분석 대상 후보로 내세우지 않습니다.
    expect(find.textContaining('후보'), findsNothing);
    // 목록에 없는 이전 기록도 합계에는 들어 있습니다.
    for (final total in ['130일', '131회', '130시간 0분', '7회']) {
      expect(find.text(total), findsOneWidget);
    }
    expect(find.textContaining('최근 1회까지 보여 줍니다'), findsOneWidget);
    expect(find.textContaining('영상 속 인물을 확정하지 않습니다'), findsOneWidget);
    expect(find.text('일부 기록을 불러오지 못했습니다. 다시 시도'), findsOneWidget);
    expect(requests, ['GET mine/joint-activity']);

    // 첫 경기로 바로 가지 않고 어느 경기인지 묻습니다. 닫으면 아무것도 연결하지 않습니다.
    await t.ensureVisible(find.text('내 영상'));
    await t.tap(find.text('내 영상'));
    await t.pumpAndSettle();
    expect(find.text('어느 경기의 영상인가요?'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(requests, hasLength(1));

    await t.tap(find.text('내 영상'));
    await t.pumpAndSettle();
    await t.tap(find.text('경기 2').last);
    await t.pumpAndSettle();
    expect(find.text('누구를 분석한 영상인가요?'), findsOneWidget);
    expect(sent, isNull);
    await t.tap(find.text('지영'));
    await t.pumpAndSettle();
    expect(sent, {'videoId': 'video-1', 'subject': 'k-1'});
    expect(requests, [
      'GET mine/joint-activity',
      'GET activities/MATCH/2',
      'POST activities/MATCH/2/analyses',
      'GET mine/joint-activity',
    ]);
  });

  testWidgets('공동 운동 기록이 없거나 실패하면 이유를 알려 준다', (t) async {
    var fail = false;
    final api = _api(
      (request) async => fail
          ? _json({'message': '기록 조회 실패'}, 500)
          : _json({
              'days': 0,
              'count': 0,
              'totalMs': 0,
              'matches': 0,
              'companions': [],
              'sessions': [],
              'unavailable': [],
            }),
    );
    await _pump(t, JointActivityScreen(transport: api.transport));
    expect(find.textContaining('아직 함께 운동한 기록이 없습니다'), findsOneWidget);
    fail = true;
    await _pump(t, const SizedBox());
    await _pump(t, JointActivityScreen(transport: api.transport));
    expect(find.text('다시 시도'), findsOneWidget);
  });

  testWidgets('근접 기록은 출석부에 참고로만 보인다', (t) async {
    final methods = <String>{};
    final api = _api((request) async {
      methods.add(request.method);
      if (request.url.path.endsWith('nearby-participants')) return _json(['a']);
      if (request.url.path.endsWith('community')) {
        return _json({
          'signedIn': true,
          'membership': 'OWNER',
          'requests': [],
          'notices': [],
          'events': [],
        });
      }
      return _json([
        {'key': 'a', 'name': '지영', 'status': 'UNMARKED'},
        {'key': 'b', 'name': '민수', 'status': 'UNMARKED'},
      ]);
    });
    await _pump(
      t,
      ClubCheckInScreen(
        api: ClubCommunityApi(api.transport, 1),
        eventId: 7,
        title: '정기모임',
        manager: true,
      ),
    );
    expect(find.text('미기록 · 근접 기록 있음'), findsOneWidget);
    expect(find.text('출석 0명 / 확정 2명'), findsOneWidget);
    expect(methods, {'GET'});
  });

  test('경기 종료 판단은 경기 탭과 모임이 함께 쓴다', () {
    expect(isMatchOver({'matchDate': '2000-01-01 19:00 ~ 21:00'}), isTrue);
    expect(isMatchOver({'matchDate': '2999-01-01 19:00 ~ 21:00'}), isFalse);
    expect(
      isMatchOver({
        'matchDate': '2999-01-01 19:00 ~ 21:00',
        'status': 'COMPLETED',
      }),
      isTrue,
    );
  });

  testWidgets('경기 탭은 인원과 점수에 따라 참가 신청과 취소를 막는다', (t) async {
    final requests = <String>[];
    Map<String, Object?> upcoming(int id, int people, {bool joined = false}) =>
        _match(id, host: 'x', joined: joined, date: '2999-01-01 19:00 ~ 21:00')
          ..['status'] = 'SCHEDULED'
          ..['participantCount'] = people;
    MatchApi.testClient = MockClient((request) async {
      requests.add('${request.method} ${request.url.path.split('/api/').last}');
      return _json([
        upcoming(1, 4),
        upcoming(2, 2),
        upcoming(3, 4, joined: true)..['scoreVersion'] = 1,
      ]);
    });
    await _pump(
      t,
      const Scaffold(
        body: SingleChildScrollView(child: MatchTab(currentUserId: 'me')),
      ),
    );
    await t.tap(find.text('경기 참가'));
    await t.pumpAndSettle();
    expect(find.text('인원 확정 4/4명'), findsNWidgets(2));
    expect(find.text('인원 대기 2/4명'), findsOneWidget);
    bool enabled(String label) => t
        .widget<FilledButton>(find.widgetWithText(FilledButton, label))
        .enabled;
    expect(enabled('모집 인원이 찼어요'), isFalse);
    expect(enabled('✓ 참가확정 · 점수 기록됨'), isFalse);
    await t.tap(find.text('참가 신청하기'));
    await t.pumpAndSettle();
    expect(requests, contains('POST matches/2/join'));
  });

  test('경기 삭제가 거절되면 이유를 알려 준다', () async {
    MatchApi.testClient = MockClient((_) async => http.Response('', 409));
    expect(await MatchApi.deleteMatch(1), contains('기록이 남은 경기'));
    MatchApi.testClient = MockClient((_) async => _json({'ok': true}));
    expect(await MatchApi.deleteMatch(1), isNull);
  });

  testWidgets('홈 달력은 읽지 못한 모임과 일정이 없는 날을 구분한다', (t) async {
    final now = DateTime.now();
    var status = 500;
    final api = _api((request) async {
      final path = request.url.path.split('groups/').last;
      return switch (path) {
        'clubs/mine/events' => _json(status == 200 ? <Object>[] : {}, status),
        'recruitments/mine' => _json([_activity(_post(20, now), null)]),
        'mine/match-links' || 'clubs/mine' => _json({}, 500),
        _ => _json({}, 404),
      };
    });
    final calendar = _Calendar();
    addTearDown(calendar.dispose);
    await _pump(
      t,
      Scaffold(
        body: ListView(
          children: [GroupCalendarPanel(calendar: calendar, api: api)],
        ),
      ),
    );
    // 일정을 읽지 못해도 읽은 모집은 보여 줍니다.
    expect(find.text('모집 20'), findsOneWidget);
    final retry = find.text('모임 일정을 불러오지 못했어요. 다시 시도');
    expect(retry, findsOneWidget);
    status = 200;
    await t.tap(retry);
    await t.pumpAndSettle();
    expect(retry, findsNothing);

    status = 401;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(retry, findsNothing);
    expect(find.text('로그인하기'), findsOneWidget);
  });

  testWidgets('내 모임 활동은 조회 실패를 일정 없음으로 표시하지 않는다', (t) async {
    final calendar = _Calendar();
    addTearDown(calendar.dispose);
    await _pump(
      t,
      GroupMyActivity(
        calendar: calendar,
        api: _api((_) async => _json({}, 500)),
      ),
    );
    expect(find.text('등록된 일정이 없어요.'), findsNothing);
    expect(find.text('모임 일정을 불러오지 못해 일정이 있는지 확인할 수 없어요.'), findsOneWidget);
    expect(find.text('모임 일정 추가'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
  });

  testWidgets('내 모임 활동 달력은 확정 일정을 보여 주고 취소 일정은 숨긴다', (t) async {
    final now = DateTime.now().add(const Duration(minutes: 1));
    final calendar = _Calendar();
    addTearDown(calendar.dispose);
    await _pump(
      t,
      GroupMyActivity(
        calendar: calendar,
        api: _api(
          (request) async => _json([
            if (request.url.path.endsWith('mine/events'))
              for (final event in [
                _event(1, now),
                _event(2, now, cancelled: true),
                _event(3, now, attending: false),
              ])
                {'clubId': 1, 'clubName': '505', 'event': event},
          ]),
        ),
      ),
    );
    final agenda = find.byType(HomeCalendar);
    Finder shown(String title) =>
        find.descendant(of: agenda, matching: find.text(title));
    expect(shown('일정 1'), findsOneWidget);
    expect(shown('일정 2'), findsNothing);
    expect(shown('일정 3'), findsOneWidget);
    expect(find.textContaining('내 참가 신청 없음'), findsWidgets);
  });

  testWidgets('비회원에게는 모임 추가 대신 로그인을 안내한다', (t) async {
    final calendar = _Calendar(guest: true);
    addTearDown(calendar.dispose);
    await _pump(
      t,
      GroupMyActivity(calendar: calendar, api: const GuestGroupApi()),
    );
    expect(find.text('모임 일정 추가'), findsNothing);
    expect(find.text('등록된 일정이 없어요.'), findsNothing);
    expect(find.text('다시 시도'), findsNothing);
    await t.tap(find.text('로그인하기'));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(GroupMyActivity), findsNothing);
  });

  testWidgets('활동 이력은 읽은 기록을 따로 보여 준다', (t) async {
    const failed = '이 기록을 불러오지 못했습니다. 다시 시도';
    Map<String, Object?> history(List<String> unavailable) => {
      for (final name in [
        'clubs',
        'recruitments',
        'companions',
        'matches',
        'analyses',
      ])
        name: <Object>[],
      'events': [
        {
          'id': 7,
          'clubId': 1,
          'clubName': '505',
          'title': '정기모임',
          'startsAt': '2026-01-02T10:00:00Z',
          'checkIn': 'PRESENT',
        },
      ],
      'unavailable': unavailable,
    };
    var matchStatus = 500, groupStatus = 200;
    MatchApi.testClient = MockClient(
      (_) async => _json([_match(1, host: 'me')], matchStatus),
    );
    final api = _api((_) async => _json(history(['analyses']), groupStatus));
    await _pump(t, ActivityHistoryScreen(memberId: 'me', api: api));
    expect(find.text('정기모임'), findsOneWidget);
    expect(find.text('모임 참가 확정 1회 · 출석 1회'), findsOneWidget);
    // 경기와 영상 분석만 실패했고 0회로 표시하지 않습니다.
    expect(find.text('경기'), findsOneWidget);
    expect(find.text('연결된 영상 분석'), findsOneWidget);
    expect(find.text(failed), findsNWidgets(2));

    matchStatus = 200;
    groupStatus = 500;
    await t.tap(find.byTooltip('새로고침'));
    await t.pumpAndSettle();
    expect(find.text('경기 (1회)'), findsOneWidget);
    expect(find.text('경기 1'), findsOneWidget);
    expect(find.text(failed), findsNWidgets(5));

    matchStatus = 500;
    await t.tap(find.byTooltip('새로고침'));
    await t.pumpAndSettle();
    expect(find.text('다시 시도'), findsOneWidget);
    groupStatus = 401;
    await t.tap(find.text('다시 시도'));
    await t.pumpAndSettle();
    expect(find.text('로그인하기'), findsOneWidget);
  });

  testWidgets('비회원 모임 탭에는 회원 전용 메뉴가 없다', (t) async {
    await _pump(
      t,
      Scaffold(
        body: SingleChildScrollView(
          child: GroupTab(
            api: GuestGroupApi(
              client: MockClient((_) async => _json([])),
              baseUrl: _base,
            ),
            forest: Colors.black,
            sand: Colors.white,
          ),
        ),
      ),
    );
    for (final tab in ['동호회 찾기', '모집']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
      for (final label in ['파트너 찾기', '관심 목록', '알림', '모집 글 작성']) {
        expect(find.text(label), findsNothing);
      }
    }
  });

  testWidgets('비회원 경기 탭은 경기가 없다고 하지 않고 로그인으로 안내한다', (t) async {
    await _pump(
      t,
      const Scaffold(body: SingleChildScrollView(child: MatchTab(guest: true))),
    );
    expect(find.text('아직 등록하거나 참가한 경기가 없어요.'), findsNothing);
    await t.tap(find.text('로그인하기'));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('모임에서 여는 새 영상 분석은 서버 분석을 먼저 고른다', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await _pump(
        t,
        const Scaffold(
          body: SingleChildScrollView(
            child: AnalysisTab(
              preferServer: true,
              forest: Colors.green,
              lime: Colors.lime,
              sand: Colors.white,
            ),
          ),
        ),
      );
      bool selected(String label) =>
          t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
      expect(selected('서버 분석'), isTrue);
      expect(selected('휴대폰 분석'), isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('다른 탭에서 등록하거나 취소한 경기는 경기 탭에 다시 들어가면 반영된다', (t) async {
    AuthService.currentUser = {'id': 'me'};
    addTearDown(() => AuthService.currentUser = null);
    var matches = [_match(1, host: 'me')];
    MatchApi.testClient = MockClient((_) async => _json(matches));
    await t.pumpWidget(const MaterialApp(home: RallyScreen()));
    await t.pumpAndSettle();
    Future<void> open(int index) async {
      await t.tap(find.byKey(ValueKey('rally-nav-$index')));
      await t.pumpAndSettle();
    }

    await open(1);
    expect(find.textContaining('경기 1'), findsOneWidget);
    expect(find.textContaining('경기 2'), findsNothing);

    await open(3);
    matches = [_match(1, host: 'me'), _match(2, host: 'me')];
    await open(1);
    expect(find.textContaining('경기 2'), findsOneWidget);

    // 손가락으로 넘겨 들어가도 같습니다.
    await open(0);
    matches = [_match(2, host: 'me')];
    await t.fling(
      find.byKey(const ValueKey('rally-page-view')),
      const Offset(-400, 0),
      1500,
    );
    await t.pumpAndSettle();
    expect(find.textContaining('경기 1'), findsNothing);
    expect(find.textContaining('경기 2'), findsOneWidget);

    // 경기 탭에서 연 달력에서 바뀐 경기도 닫으면 반영됩니다.
    await t.tap(find.byTooltip('경기 달력 열기'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    matches = [_match(1, host: 'me')];
    Navigator.of(t.element(find.byType(HomeCalendar).last)).pop();
    await t.pumpAndSettle();
    expect(find.textContaining('경기 1'), findsOneWidget);
    expect(find.textContaining('경기 2'), findsNothing);
  });
}
