import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_detail.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

class _Server {
  String membership = 'OWNER';
  bool closed = false;
  final writes = <String>[];
  final notices = <Map<String, Object?>>[
    {
      'id': 5,
      'title': '첫 공지',
      'body': '첫 내용',
      'createdAt': '2099-01-02T03:00:00Z',
      'editedAt': null,
    },
    {'id': 4, 'title': '예전 공지', 'body': '예전 내용'},
  ];

  Object _community() => {
    'signedIn': true,
    'membership': membership,
    'closed': closed,
    'requests': [],
    'notices': notices,
    'events': [],
    'members': ['회장', '민수'],
    'memberProfiles': [
      {'name': '회장', 'owner': true},
      {'name': '민수', 'owner': false, 'id': 12},
    ],
  };

  late final client = MockClient((request) async {
    final path = request.url.path.split('/groups/').last;
    if (request.method != 'GET') {
      writes.add('${request.method} $path ${request.body}'.trim());
      if (request.method == 'PUT' && path == 'clubs/1/notices/5') {
        notices[0] = {
          ...notices[0],
          ...jsonDecode(request.body) as Map<String, Object?>,
          'editedAt': '2099-01-03T03:00:00Z',
        };
      }
      if (path == 'clubs/1/notices/4') notices.removeLast();
      if (path == 'clubs/1/owner') membership = 'MEMBER';
      if (request.method == 'DELETE' && path == 'clubs/1') closed = true;
    }
    final Object body = switch (path) {
      'mine/favorites/CLUB/1' => {'signedIn': true, 'saved': false},
      'clubs/1' when request.method == 'GET' => {
        'club': {
          'id': 1,
          'name': '랠리 동호회',
          'region': '서울',
          'venue': '체육관',
          'schedule': '매주 토요일',
          'description': '',
          'membership': membership,
          'closed': closed,
        },
        'manager': membership == 'OWNER',
        'recruitments': [],
      },
      'clubs/1/board' => [],
      'clubs/1/finance' => {
        'manager': membership == 'OWNER',
        'month': '2099-01',
        'balance': 0,
        'monthlyIncome': 0,
        'monthlyExpense': 0,
        'defaultMonthlyFee': null,
        'charges': [],
        'entries': [],
      },
      _ => _community(),
    };
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  });
}

void main() {
  Future<_Server> open(WidgetTester t, {_Server? server}) async {
    final fixture = server ?? _Server();
    await t.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(
            client: fixture.client,
            baseUrl: 'http://rally.test/api',
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return fixture;
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  testWidgets('다른 게시판을 본 뒤에도 홈의 공지를 누르면 공지사항이 열린다', (t) async {
    await open(t);
    await tap(t, find.widgetWithText(ChoiceChip, '게시판'));
    await tap(t, find.text('자유게시판'));
    expect(find.text('공지 쓰기'), findsNothing);
    await tap(t, find.widgetWithText(ChoiceChip, '홈'));
    await tap(t, find.text('첫 공지'));
    expect(find.text('공지 쓰기'), findsOneWidget);
  });

  testWidgets('운영자는 공지를 수정하고 확인 후 삭제하며 회원은 할 수 없다', (t) async {
    final server = await open(t);
    await tap(t, find.widgetWithText(ChoiceChip, '게시판'));
    expect(find.textContaining('2099년 1월 2일'), findsOneWidget);
    await tap(t, find.text('첫 공지'));
    await tap(t, find.text('공지 수정'));
    expect(find.widgetWithText(TextFormField, '첫 내용'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, '첫 공지'), '바뀐 공지');
    await tap(t, find.text('저장'));
    expect(server.writes.single, startsWith('PUT clubs/1/notices/5'));
    expect(find.text('바뀐 공지'), findsOneWidget);
    expect(find.textContaining('수정됨'), findsOneWidget);

    await tap(t, find.text('예전 공지'));
    await tap(t, find.text('공지 삭제').last);
    expect(server.writes, hasLength(1));
    await tap(t, find.widgetWithText(FilledButton, '삭제'));
    expect(server.writes.last, 'DELETE clubs/1/notices/4');
    expect(find.text('예전 공지'), findsNothing);

    server.membership = 'MEMBER';
    await tap(t, find.byTooltip('동호회 활동 새로고침'));
    expect(find.text('바뀐 공지'), findsOneWidget);
    expect(find.text('공지 수정'), findsNothing);
  });

  testWidgets('운영자를 위임하면 일반 회원 화면으로 바뀐다', (t) async {
    final server = await open(t);
    await tap(t, find.widgetWithText(ChoiceChip, '운영 관리'));
    await tap(t, find.text('운영자 위임'));
    expect(find.widgetWithText(SimpleDialogOption, '회장'), findsNothing);
    await tap(t, find.widgetWithText(SimpleDialogOption, '민수'));
    expect(server.writes, isEmpty);
    await tap(t, find.widgetWithText(FilledButton, '위임'));
    expect(server.writes.single, 'PUT clubs/1/owner {"memberId":12}');
    expect(find.widgetWithText(ChoiceChip, '운영 관리'), findsNothing);
  });

  testWidgets('운영을 종료하면 기록 조회와 정산만 남는다', (t) async {
    final server = await open(t);
    await tap(t, find.widgetWithText(ChoiceChip, '운영 관리'));
    await tap(t, find.text('동호회 운영 종료'));
    await tap(t, find.text('돌아가기'));
    expect(server.writes, isEmpty);
    await tap(t, find.text('동호회 운영 종료'));
    await tap(t, find.widgetWithText(FilledButton, '운영 종료'));
    expect(server.writes.single, 'DELETE clubs/1');
    expect(find.text('동호회 운영자 · 운영 종료'), findsOneWidget);
    expect(find.text('회비·정산 및 장부'), findsOneWidget);
    expect(find.text('운영자 위임'), findsNothing);
    await tap(t, find.widgetWithText(ChoiceChip, '일정'));
    expect(find.text('일정 등록'), findsNothing);
    await tap(t, find.widgetWithText(ChoiceChip, '게시판'));
    expect(find.text('첫 공지'), findsOneWidget);
    expect(find.text('공지 쓰기'), findsNothing);
    await tap(t, find.text('자유게시판'));
    expect(find.text('글쓰기'), findsNothing);
  });

  testWidgets('운영이 종료된 동호회에는 가입 신청할 수 없다', (t) async {
    await open(
      t,
      server: _Server()
        ..membership = 'NONE'
        ..closed = true,
    );
    expect(find.text('운영이 종료된 동호회입니다.'), findsOneWidget);
    expect(find.text('가입 신청'), findsNothing);
  });
}
