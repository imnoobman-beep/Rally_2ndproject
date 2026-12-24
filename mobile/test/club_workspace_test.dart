import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_detail.dart';
import 'package:rally_mobile/screens/club_finance_screen.dart';
import 'package:rally_mobile/services/club_finance_api.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

http.Response _json(Object value) => http.Response.bytes(
  utf8.encode(jsonEncode(value)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _charge(
  int id,
  String title, {
  int? eventId,
  bool mine = true,
}) => {
  'id': id,
  'batchId': id,
  'amount': 10000,
  'title': title,
  'member': mine ? '내 이름' : '다른 회원',
  'dueOn': '2099-12-31',
  'paidAt': null,
  'eventId': eventId,
  'mine': mine,
};

Map<String, Object?> _finance({bool manager = true}) => {
  'manager': manager,
  'month': '2026-12',
  'balance': manager ? 10000 : null,
  'monthlyIncome': manager ? 10000 : null,
  'monthlyExpense': manager ? 0 : null,
  'defaultMonthlyFee': 10000,
  'charges': [
    _charge(1, '12월 회비'),
    _charge(2, '다른 회원 회비', mine: false),
    _charge(3, '토요 모임 비용', eventId: 2),
    _charge(4, '수요 모임 비용', eventId: 3),
  ].where((charge) => manager || charge['mine'] == true).toList(),
  'entries': manager
      ? [
          {
            'direction': 'EXPENSE',
            'title': '셔틀 구입',
            'amount': 1000,
            'bookedOn': '2026-12-01',
          },
        ]
      : [],
};

class _ClubFixture {
  _ClubFixture(this.membership);
  String membership;
  bool signedIn = true;
  bool denyBoard = false;
  bool approved = false;
  bool withProfiles = false;
  bool removed = false;
  int privateReads = 0;

  late final client = MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/mine/favorites/CLUB/1')) {
      return _json({'signedIn': true, 'saved': false});
    }
    if (path.endsWith('/clubs/1/community') ||
        path.endsWith('/clubs/1/memberships/9') ||
        path.endsWith('/clubs/1/memberships/12')) {
      if (request.method == 'DELETE') {
        expect(path, endsWith('/memberships/12'));
        removed = true;
      }
      if (request.method == 'PUT') {
        expect(jsonDecode(request.body), {'approved': true});
        approved = true;
      }
      return _json({
        'signedIn': signedIn,
        'membership': membership,
        'requests': membership == 'OWNER' && !approved
            ? [
                {'id': 9, 'name': '신청자'},
              ]
            : [],
        'notices': [
          {'title': '내부 공지', 'body': '회원 전용 내용'},
        ],
        'events': [],
        'members': ['내부 회원'],
        if (withProfiles)
          'memberProfiles': [
            {'name': '운영자 이름', 'owner': true},
            if (!removed)
              {
                'name': '일반 회원',
                'owner': false,
                if (membership == 'OWNER') 'id': 12,
              },
          ],
      });
    }
    if (path.endsWith('/clubs/1')) {
      return _json({
        'club': {
          'id': 1,
          'name': '랠리 동호회',
          'region': '서울',
          'venue': '체육관',
          'schedule': '매주 토요일',
          'description': '공개 동호회 소개',
          'membership': membership,
        },
        'manager': membership == 'OWNER',
        'recruitments': [],
      });
    }
    if (path.endsWith('/clubs/1/board')) {
      privateReads++;
      if (denyBoard && request.url.queryParameters.containsKey('category')) {
        return http.Response('{"message":"Forbidden"}', 403);
      }
      return _json([]);
    }
    if (path.endsWith('/clubs/1/finance')) {
      privateReads++;
      return _json(_finance(manager: membership == 'OWNER'));
    }
    throw StateError('Unexpected request: ${request.method} ${request.url}');
  });
}

void main() {
  testWidgets('로그인되지 않은 사용자는 회원 상태가 남아도 내부 공간에 들어갈 수 없다', (tester) async {
    final fixture = _ClubFixture('OWNER')..signedIn = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('동호회 공간 입장'), findsNothing);
    expect(find.text('운영 관리'), findsNothing);
    expect(find.text('내부 공지'), findsNothing);
    expect(find.text('가입 신청'), findsNothing);
    expect(fixture.privateReads, 0);
  });

  testWidgets('공개 프로필에서 입장 시 회원 자격을 재확인한다', (tester) async {
    final fixture = _ClubFixture('MEMBER');
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
          showPublicProfile: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    fixture.membership = 'CANCELLED';
    await tester.tap(find.text('동호회 공간 입장'));
    await tester.pumpAndSettle();
    expect(find.text('동호회 공간 입장'), findsNothing);
    expect(find.text('내부 공지'), findsNothing);
    expect(find.text('가입 신청'), findsOneWidget);
    expect(fixture.privateReads, 0);
  });

  testWidgets('게시판 권한 거절 이후 탈퇴 상태를 반영하고 글쓰기를 숨긴다', (tester) async {
    final fixture = _ClubFixture('MEMBER');
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('게시판'));
    await tester.pumpAndSettle();
    fixture.membership = 'CANCELLED';
    fixture.denyBoard = true;
    await tester.tap(find.text('자유게시판'));
    await tester.pumpAndSettle();
    expect(find.text('글쓰기'), findsNothing);
    expect(find.text('가입 신청'), findsOneWidget);
    expect(find.text('공지사항'), findsNothing);
  });

  testWidgets('동호회 일정에서 교류전·리그 기능을 제거한다', (tester) async {
    final fixture = _ClubFixture('OWNER');
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
          showSchedule: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('동호회 교류전·리그'), findsNothing);
    expect(find.text('일정 등록'), findsOneWidget);
  });

  testWidgets('탐색 시 가입자도 공개 프로필을 먼저 보고 내부 공간으로 진입한다', (tester) async {
    final fixture = _ClubFixture('MEMBER');
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
          showPublicProfile: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('공개 동호회 소개'), findsOneWidget);
    expect(find.text('내부 공지'), findsNothing);
    expect(find.text('운영 관리'), findsNothing);
    expect(fixture.privateReads, 0);

    await tester.tap(find.text('동호회 공간 입장'));
    await tester.pumpAndSettle();
    expect(find.text('내부 공지'), findsOneWidget);
    expect(find.text('공개 동호회 소개'), findsNothing);
    expect(find.text('운영 관리'), findsNothing);
    await tester.tap(find.text('회원'));
    await tester.pumpAndSettle();
    expect(find.text('내부 회원'), findsOneWidget);
    expect(find.text('가입 신청'), findsNothing);
  });

  testWidgets('비회원은 공개 프로필만 이용하고 내부 정보나 운영 메뉴를 보지 못한다', (tester) async {
    final fixture = _ClubFixture('NONE');
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('가입 신청'), findsOneWidget);
    expect(find.text('동호회 공간 입장'), findsNothing);
    expect(find.text('내부 공지'), findsNothing);
    expect(find.text('내부 회원'), findsNothing);
    expect(find.text('운영 관리'), findsNothing);
    expect(fixture.privateReads, 0);
  });

  testWidgets('운영자 가입 승인은 운영 관리에서 처리하고 공지는 게시판에서 작성한다', (tester) async {
    final fixture = _ClubFixture('OWNER');
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('회원'));
    await tester.pumpAndSettle();
    expect(find.text('신청자'), findsNothing);
    await tester.tap(find.text('운영 관리'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('승인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('승인'));
    await tester.pumpAndSettle();
    expect(fixture.approved, isTrue);
    expect(find.text('신청자'), findsNothing);
    await tester.ensureVisible(find.text('게시판'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('게시판'));
    await tester.pumpAndSettle();
    expect(find.text('공지사항'), findsOneWidget);
    expect(find.text('공지 쓰기'), findsOneWidget);
    expect(find.text('자유게시판'), findsOneWidget);
    expect(find.text('활동 후기'), findsOneWidget);
  });

  testWidgets('운영자만 회원 자격 종료 가능하고 확인 후 반영한다', (tester) async {
    final fixture = _ClubFixture('OWNER')..withProfiles = true;
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDetailScreen(
          id: 1,
          recruitmentApi: RecruitmentApi(client: fixture.client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('회원'));
    await tester.pumpAndSettle();
    final action = find.byTooltip('회원 자격 종료');
    expect(action, findsOneWidget);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(fixture.removed, isFalse);
    await tester.tap(find.widgetWithText(FilledButton, '회원 자격 종료'));
    await tester.pumpAndSettle();
    expect(fixture.removed, isTrue);
    expect(find.text('일반 회원'), findsNothing);
    fixture.membership = 'MEMBER';
    fixture.removed = false;
    await tester.tap(find.byTooltip('동호회 활동 새로고침'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('회원 자격 종료'), findsNothing);
  });

  testWidgets('회비 월과 납부 상태를 함께 필터링한다', (tester) async {
    final data = _finance();
    data['charges'] = [
      {..._charge(1, '이번 달 미납'), 'period': '2026-12'},
      {
        ..._charge(2, '이번 달 납부'),
        'period': '2026-12',
        'paidAt': '2026-12-01T00:00:00Z',
      },
      {..._charge(3, '지난 달 회비'), 'period': '2026-11'},
    ];
    final client = GroupClient(client: MockClient((_) async => _json(data)));
    await tester.pumpWidget(
      MaterialApp(home: ClubFinanceScreen(transport: client, clubId: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('이번 달 미납'), findsOneWidget);
    expect(find.text('지난 달 회비'), findsNothing);
    final filter = find.widgetWithText(ChoiceChip, '납부 완료');
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.text('이번 달 미납'), findsNothing);
    expect(find.text('이번 달 납부'), findsOneWidget);
  });

  test('잘못된 서버 응답은 화면 예외 대신 공통 오류가 된다', () async {
    final client = GroupClient(
      client: MockClient((_) async => _json({'period': 42})),
    );
    await expectLater(
      client.request('GET', [
        'test',
      ], (data) => GroupClient.object(data)['period'] as String),
      throwsA(isA<GroupRequestException>()),
    );
  });

  test('운영자의 개인 회비는 서버가 본인이라고 표시한 청구만 포함한다', () {
    final finance = ClubFinance.fromJson(_finance());
    expect(finance.personalChargesAvailable, isTrue);
    expect(finance.personalCharges.map((charge) => charge.id), [1, 3, 4]);
  });

  testWidgets('회비, 모임 비용, 장부 화면을 분리한다', (tester) async {
    final client = GroupClient(
      client: MockClient((_) async => _json(_finance())),
    );
    await tester.pumpWidget(
      MaterialApp(home: ClubFinanceScreen(transport: client, clubId: 1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('12월 회비'), findsOneWidget);
    expect(find.text('토요 모임 비용'), findsNothing);
    await tester.tap(find.text('모임 비용'));
    await tester.pumpAndSettle();
    expect(find.text('12월 회비'), findsNothing);
    expect(find.text('토요 모임 비용'), findsOneWidget);
    await tester.tap(find.text('수입·지출 장부'));
    await tester.pumpAndSettle();
    expect(find.text('동호회 잔액'), findsOneWidget);
    expect(find.text('셔틀 구입'), findsOneWidget);
  });

  testWidgets('특정 일정 비용 분담 진입 시 그 일정 청구만 표시한다', (tester) async {
    final client = GroupClient(
      client: MockClient((_) async => _json(_finance())),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ClubFinanceScreen(transport: client, clubId: 1, eventId: 2),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('토요 모임 비용'), findsOneWidget);
    expect(find.text('수요 모임 비용'), findsNothing);
    expect(find.text('12월 회비'), findsNothing);
    expect(find.text('이 일정 비용 분담'), findsOneWidget);
  });

  testWidgets('운영자도 개인 화면에서는 다른 회원 청구나 관리 버튼을 보지 않는다', (tester) async {
    final client = GroupClient(
      client: MockClient((_) async => _json(_finance())),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ClubFinanceScreen(transport: client, clubId: 1, personal: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('12월 회비'), findsOneWidget);
    expect(find.text('다른 회원 회비'), findsNothing);
    expect(find.text('월 회비 청구'), findsNothing);
    expect(find.text('납부 확인'), findsNothing);
  });
}
