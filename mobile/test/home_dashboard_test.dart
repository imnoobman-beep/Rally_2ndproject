import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/home_tab.dart';
import 'package:rally_mobile/services/guest_group_api.dart';
import 'package:rally_mobile/services/rally_calendar.dart';
import 'package:rally_mobile/services/recruitment_api.dart';
import 'package:rally_mobile/theme.dart';
import 'package:rally_mobile/widgets/home_next_match.dart';
import 'package:rally_mobile/widgets/home_recruitments.dart';

class _Posts extends GuestGroupApi {
  const _Posts(this.posts);
  final List<Recruitment> posts;

  @override
  Future<List<Recruitment>> list() async => posts;
}

Recruitment _post(
  int id,
  String title,
  DateTime at, {
  RecruitmentState? state,
}) => Recruitment(
  id: id,
  title: title,
  type: id.isEven ? RecruitmentType.partner : RecruitmentType.guest,
  startsAt: at,
  location: '수원 배드민턴 전용체육관',
  capacity: 4,
  approved: 3,
  fee: 10000,
  description: '',
  state: state ?? RecruitmentState.open,
);

void main() {
  final now = DateTime(2026, 12, 25, 12);

  test('the next match skips finished, unrelated and past ones', () {
    final next = NextMatch.pick(
      memberId: 'me',
      now: now,
      matches: [
        {
          'id': 1,
          'hostId': 'me',
          'matchDate': '2026-12-25 09:00',
          'title': '지난',
        },
        {
          'id': 2,
          'hostId': 'you',
          'matchDate': '2026-12-25 13:00',
          'title': '남의',
        },
        {
          'id': 3,
          'hostId': 'you',
          'joined': true,
          'matchDate': '2026-12-26 19:00 ~ 21:00',
          'title': '저녁 복식',
          'locationName': '수원',
          'participantCount': 3,
        },
        {
          'id': 4,
          'hostId': 'me',
          'status': 'COMPLETED',
          'matchDate': '2026-12-25 20:00',
        },
      ],
      entries: [
        CalendarEntry(
          id: 'match:3',
          kind: CalendarKind.joined,
          day: DateTime(2026, 12, 26),
          title: '중복',
        ),
        CalendarEntry(
          id: 'memo:1',
          kind: CalendarKind.memo,
          day: DateTime(2026, 12, 25),
          title: '메모',
        ),
      ],
    )!;
    expect(next.title, '저녁 복식');
    expect(next.people, 3);
    expect(homeDay(next.startsAt, now), '내일');
    expect(homeTime(next.startsAt), '오후 7시');
  });

  test('a calendar-only match is used, with or without a time', () {
    NextMatch? pick(String details) => NextMatch.pick(
      memberId: 'me',
      now: now,
      matches: const [],
      entries: [
        CalendarEntry(
          id: 'match:9',
          kind: CalendarKind.joined,
          day: DateTime(2026, 12, 25),
          title: '오늘 경기',
          details: details,
        ),
      ],
    );
    expect(pick('19:30 · 영통체육관')!.place, '영통체육관');
    expect(pick('영통체육관')!.hasTime, isFalse);
    expect(pick('09:00 · 영통체육관'), isNull);
  });

  for (final width in [320.0, 400.0]) {
    testWidgets('home shows open posts and opens other tabs at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 2400);
      addTearDown(tester.view.reset);
      final opened = <int>[];
      final soon = DateTime.now().add(const Duration(days: 1));
      final calendar = RallyCalendar(guest: true, memberId: 'home-test');
      addTearDown(calendar.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: rallyTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeTab(
                guest: true,
                calendar: calendar,
                recruitments: _Posts([
                  _post(1, '게스트 모십니다', soon),
                  _post(2, '복식 파트너 구해요', soon),
                  _post(3, '마감된 글', soon, state: RecruitmentState.closed),
                ]),
                onOpenTab: opened.add,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('게스트 모십니다'), findsOneWidget);
      expect(find.text('마감된 글'), findsNothing);
      expect(find.text('1자리'), findsNWidgets(2));

      await tester.tap(
        find
            .descendant(
              of: find.byType(HomeRecruitments),
              matching: find.text('파트너'),
            )
            .first,
      );
      await tester.pump();
      expect(find.text('게스트 모십니다'), findsNothing);
      expect(find.text('복식 파트너 구해요'), findsOneWidget);

      await tester.tap(find.text('경기 등록'));
      await tester.tap(find.text('영상 분석'));
      await tester.tap(find.text('전체 보기'));
      expect(opened, [1, 2, 3]);
      expect(tester.takeException(), isNull);
    });
  }
}
