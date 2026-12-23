import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_directory_card.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/services/club_api.dart';
import 'package:rally_mobile/services/club_community_api.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

void main() {
  testWidgets('검색 카드의 정보량이 달라도 크기가 같고 전체를 누를 수 있다', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const short = Club(1, '랠리', '서울', '구장', '토요일', '');
    const long = Club(
      2,
      '아주 아주 긴 이름을 가진 배드민턴 동호회',
      '서울특별시 동작구',
      '매우 긴 이름의 실내 배드민턴 체육관',
      '매주 월요일, 수요일, 금요일 저녁 8시부터 10시까지',
      '소개',
      memberCount: 132,
      monthlyFee: 35000,
      recruiting: true,
    );
    int? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              DiscoveryClubCard(
                key: const ValueKey('short'),
                club: short,
                onOpen: () => opened = 1,
              ),
              DiscoveryClubCard(
                key: const ValueKey('long'),
                club: long,
                onOpen: () => opened = 2,
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('short'))),
      tester.getSize(find.byKey(const ValueKey('long'))),
    );
    expect(find.text('회비 미등록'), findsOneWidget);
    expect(find.text('월 회비 35,000원'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('long')));
    expect(opened, 2);
  });

  testWidgets('큰 글씨에서도 검색 결과의 크기를 일관되게 유지한다', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const club = Club(
      1,
      '랠리 동호회',
      '서울',
      '체육관',
      '정기 토요모임',
      '',
      monthlyFee: 10000,
      recruiting: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              DiscoveryClubCard(
                key: const ValueKey(1),
                club: club,
                onOpen: () {},
              ),
              DiscoveryClubCard(
                key: const ValueKey(2),
                club: club,
                onOpen: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey(1))),
      tester.getSize(find.byKey(const ValueKey(2))),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('MY 동호회 카드는 실제 소속 상태와 다음 일정, 입장 기능을 제공한다', (tester) async {
    var opened = false;
    final club = Club(
      1,
      '랠리 동호회',
      '서울',
      '체육관',
      '매주 토요일',
      '',
      membership: ClubMembership.owner,
      memberCount: 10,
      nextEventAt: DateTime(2099, 12, 20, 10),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MyClubCard(club: club, onOpen: () => opened = true),
        ),
      ),
    );
    expect(find.text('운영자'), findsOneWidget);
    expect(find.text('회원 10명'), findsOneWidget);
    expect(find.text('다음 모임'), findsOneWidget);
    expect(find.text('예정된 일정 없음'), findsNothing);
    await tester.tap(find.text('동호회 입장'));
    expect(opened, isTrue);
  });

  testWidgets('모임 메뉴에서 교류전은 제거되고 MY 카드가 보조 기능보다 앞에 표시된다', (tester) async {
    final api = RecruitmentApi(
      client: MockClient((request) async {
        expect(request.url.path, endsWith('/clubs/mine'));
        return http.Response.bytes(
          utf8.encode(
            jsonEncode([
              {
                'id': 1,
                'name': '랠리 동호회',
                'region': '서울',
                'venue': '체육관',
                'schedule': '토요일',
                'description': '',
                'membership': 'OWNER',
              },
            ]),
          ),
          200,
        );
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
    expect(find.text('교류전·리그'), findsNothing);
    expect(find.text('동호회 입장'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(MyClubCard)).dy,
      lessThan(tester.getTopLeft(find.text('동호회 개설')).dy),
    );
  });
}
