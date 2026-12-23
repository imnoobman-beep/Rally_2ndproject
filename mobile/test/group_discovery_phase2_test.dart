import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/club_directory_card.dart';
import 'package:rally_mobile/screens/club_directory_map.dart';
import 'package:rally_mobile/screens/group_tab.dart';
import 'package:rally_mobile/services/club_api.dart';
import 'package:rally_mobile/services/group_venue.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

class _MemoryTiles extends TileProvider {
  final _pixel = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQABpfZFQAAAAABJRU5ErkJggg==',
    ),
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _pixel;
}

void main() {
  test('공유 체육관 마커에는 모든 동호회가 포함되고 레거시 장소는 제외된다', () {
    const venue = GroupVenue(
      name: '테스트 구장',
      address: '테스트 주소',
      latitude: 37.5,
      longitude: 127,
    );
    const clubs = [
      Club(1, 'A', '지역', '구장', '일정', '', venueInfo: venue),
      Club(2, 'B', '지역', '구장', '일정', '', venueInfo: venue),
      Club(3, 'C', '지역', '직접 입력', '일정', ''),
    ];
    final pins = clubMapPins(clubs);
    expect(pins.length, 1);
    expect(pins.values.single.map((club) => club.id), [1, 2]);
  });

  testWidgets('지도에서 공동 장소를 선택하고 해당 동호회 상세로 이동할 수 있다', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const venue = GroupVenue(
      name: '공유 구장',
      address: '테스트 주소',
      latitude: 37.5,
      longitude: 127,
    );
    const clubs = [
      Club(1, '공유 동호회 A', '지역', '공유 구장', '일정', '', venueInfo: venue),
      Club(2, '공유 동호회 B', '지역', '공유 구장', '일정', '', venueInfo: venue),
      Club(3, '직접 입력 동호회', '지역', '직접 입력', '일정', ''),
    ];
    int? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: ClubDirectoryMap(
          clubs: clubs,
          tileProvider: _MemoryTiles(),
          onOpen: (club) => opened = club.id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('동호회 3개 · 장소 등록 2개 · 지도 미등록 1개'), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('선택 장소 · 2개'), findsOneWidget);
    expect(find.text('공유 동호회 A'), findsOneWidget);
    expect(find.text('공유 동호회 B'), findsOneWidget);
    expect(find.text('직접 입력 동호회'), findsNothing);
    await tester.tap(find.text('공유 동호회 A'));
    expect(opened, 1);
    await tester.tap(find.text('전체 보기'));
    await tester.pumpAndSettle();
    expect(find.text('전체 검색 결과'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MY 동호회의 일정 버튼은 입장과 별도로 동작한다', (tester) async {
    var scheduleOpened = 0;
    var clubOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MyClubCard(
            club: const Club(1, '내 동호회', '서울', '구장', '일정', ''),
            onOpen: () => clubOpened++,
            onSchedule: () => scheduleOpened++,
          ),
        ),
      ),
    );
    // The schedule button and schedule label are distinct controls.
    await tester.tap(find.widgetWithText(TextButton, '일정'));
    expect(scheduleOpened, 1);
    expect(clubOpened, 0);
    await tester.tap(find.text('동호회 입장'));
    expect(clubOpened, 1);
  });

  testWidgets('모임 탭 전환 후 동호회 검색어와 모집 필터가 유지되고 초기화 가능하다', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final searches = <String>[];
    final api = RecruitmentApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/clubs') &&
            !request.url.path.endsWith('/mine/clubs')) {
          searches.add(request.url.queryParameters['name'] ?? '');
        }
        return http.Response.bytes(utf8.encode(jsonEncode([])), 200);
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
    await tester.tap(find.text('동호회 찾기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '동작');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(searches.last, '동작');
    await tester.tap(find.text('모집'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '복식');
    await tester.tap(find.widgetWithText(FilterChip, '모집 중만'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동호회 찾기'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '동작',
    );
    expect(searches.last, '동작');
    await tester.tap(find.text('모집'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '복식',
    );
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, '모집 중만'))
          .selected,
      isTrue,
    );
    await tester.tap(find.byTooltip('모집 필터 초기화'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, '모집 중만'))
          .selected,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });
}
