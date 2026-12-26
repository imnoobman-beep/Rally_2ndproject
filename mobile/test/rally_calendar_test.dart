import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart' show RallyScreen;
import 'package:rally_mobile/screens/match_tab.dart';
import 'package:rally_mobile/services/match_api.dart';
import 'package:rally_mobile/services/rally_calendar.dart';
import 'package:rally_mobile/widgets/calendar_prompt.dart';
import 'package:rally_mobile/widgets/home_calendar.dart';

void main() {
  testWidgets(
    'match heading opens the same calendar with attendance below the grid',
    (tester) async {
      await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'rally_shortcut_',
        );
        Hive.init(directory.path);
        await Hive.openBox<String>('rally_attendance_v1');
        addTearDown(() async {
          await Hive.close();
          await directory.delete(recursive: true);
        });
      });
      await tester.pumpWidget(
        const MaterialApp(home: RallyScreen(guest: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('경기'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('경기 달력 열기'));
      await tester.pumpAndSettle();

      final panel = find.byType(HomeCalendar);
      final grid = find.descendant(of: panel, matching: find.byType(GridView));
      final attendance = find.text('오늘 출석하기');
      final agenda = find.text('메모 추가');
      expect(panel, findsOneWidget);
      expect(
        tester.getBottomLeft(grid).dy,
        lessThan(tester.getTopLeft(attendance).dy),
      );
      expect(
        tester.getBottomLeft(attendance).dy,
        lessThan(tester.getTopLeft(agenda).dy),
      );
      expect(
        find.ancestor(of: attendance, matching: find.byType(Card)),
        findsOneWidget,
      );
    },
  );
  for (final returnsId in [true, false]) {
    testWidgets(
      'new match links to the calendar when the server returns ID: $returnsId',
      (tester) async {
        final calendar = _MemoryCalendar();
        addTearDown(calendar.dispose);
        Map? created;
        var registrations = 0;
        final existing = <String, dynamic>{
          'id': 92,
          'title': 'Doubles',
          'hostId': 'member',
          'locationName': 'Rally Gym',
          'matchDate': '${calendarDayKey(DateTime.now())} 19:00 ~ 21:00',
        };
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/places')) {
            return http.Response(
              '[{"place_name":"Rally Gym","venue_type":"체육관"}]',
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path.endsWith('/matches')) {
            final body = jsonDecode(request.body) as Map;
            expect(body['title'], 'Doubles');
            expect(body['locationName'], 'Rally Gym');
            registrations++;
            created = {...body, 'id': 123};
            return http.Response(
              returnsId ? '{"ok":true,"id":123}' : '{"ok":true}',
              200,
            );
          }
          if (request.url.path.endsWith('/matches')) {
            return http.Response.bytes(
              utf8.encode(jsonEncode([existing, ?created])),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('[]', 200);
        });
        MatchApi.testClient = client;
        addTearDown(() => MatchApi.testClient = null);
        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: MatchTab(calendar: calendar, currentUserId: 'member'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          Future<void> tap(String label) async {
            final target = find.text(label);
            await tester.ensureVisible(target);
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          await tap('새 경기 등록');
          await tester.enterText(find.byType(TextField).first, 'Doubles');
          await tap('검색');
          await tap('Rally Gym (체육관)');
          await tap('경기 등록하기');
          expect(registrations, 0);
          await tap('예');
          expect(registrations, 1);
          expect(calendar.entries.single.id, 'match:123');
          expect(calendar.entries.single.kind, CalendarKind.hosted);
          expect(find.byType(BottomSheet), findsNothing);
        }, () => client);
      },
    );
  }
  testWidgets(
    'participation honors the calendar choice and removes on cancellation',
    (tester) async {
      final calendar = _MemoryCalendar();
      addTearDown(calendar.dispose);
      final day = calendarDayKey(DateTime.now().add(const Duration(days: 3)));
      var joined = false;
      var failJoin = false;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/join')) {
          if (failJoin) return http.Response('{}', 500);
          joined = request.method == 'POST';
          return http.Response('{"ok":true}', 200);
        }
        if (request.url.path.endsWith('/matches')) {
          return http.Response(
            jsonEncode([
              {
                'id': 42,
                'title': 'Doubles',
                'matchDate': '$day 19:00 ~ 21:00',
                'hostId': 'host',
                'joined': joined,
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      MatchApi.testClient = client;
      addTearDown(() => MatchApi.testClient = null);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MatchTab(calendar: calendar, currentUserId: 'member'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tap(String label) async {
          final target = find.text(label);
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        await tap('경기 참가');
        await tap('참가 신청하기');
        await tap('아니오');
        expect(joined, isTrue);
        expect(calendar.entries, isEmpty);
        await tap('✓ 참가확정 (취소하기)');

        failJoin = true;
        await tap('참가 신청하기');
        await tap('예');
        expect(joined, isFalse);
        expect(calendar.entries, isEmpty);

        failJoin = false;
        await tap('참가 신청하기');
        await tap('예');
        expect(joined, isTrue);
        expect(calendar.entries.single.kind, CalendarKind.joined);

        await tap('✓ 참가확정 (취소하기)');
        expect(joined, isFalse);
        expect(calendar.entries, isEmpty);
      }, () => client);
    },
  );
  test(
    'match IDs deduplicate and remove edited events without removing memos',
    () async {
      final dir = await Directory.systemTemp.createTemp('rally_calendar_');
      Hive.init(dir.path);
      const box = 'rally_attendance_v1';
      await Hive.openBox<String>(box);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });

      final calendar = RallyCalendar(guest: false, memberId: 'member');
      final date = DateTime(2027, 1, 5);
      final match = <String, dynamic>{
        'title': '저녁 복식',
        'matchDate': '2027-01-05 19:00 ~ 21:00',
        'locationName': '라켓 체육관',
      };
      final memo = CalendarEntry(
        id: 'memo:1',
        kind: CalendarKind.memo,
        day: date,
        title: '준비물',
      );
      await Future.wait([
        calendar.addMatch(42, match, CalendarKind.joined),
        calendar.save(memo),
      ]);
      final linked = calendar.entries.firstWhere(
        (entry) => entry.id == 'match:42',
      );
      expect(linked.details, '19:00 ~ 21:00 · 라켓 체육관');
      await calendar.save(
        CalendarEntry(
          id: linked.id,
          kind: linked.kind,
          day: DateTime(2027, 1, 6),
          details: linked.details,
          title: '개인 제목',
          note: '셔틀콕 챙기기',
        ),
      );
      await calendar.addMatch(42, match, CalendarKind.joined);
      calendar.dispose();

      await Hive.box<String>(box).close();
      await Hive.openBox<String>(box);
      final reopened = RallyCalendar(guest: false, memberId: 'member');
      final another = RallyCalendar(guest: false, memberId: 'another');
      final guest = RallyCalendar(guest: true, memberId: 'member');
      await Future.wait([reopened.load(), another.load(), guest.load()]);
      expect(reopened.entries.map((entry) => entry.title), ['개인 제목', '준비물']);
      expect(reopened.entries.first.day, DateTime(2027, 1, 6));
      expect(another.entries, isEmpty);
      expect(guest.entries, isEmpty);
      await reopened.removeMatch(42);
      expect(reopened.entries.single.title, '준비물');
      reopened.dispose();
      another.dispose();
      guest.dispose();
    },
  );

  testWidgets('calendar prompt returns yes or no', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await askToAddToCalendar(context),
              child: const Text('등록'),
            ),
          ),
        ),
      ),
    );
    for (final (label, value) in [('예', true), ('아니오', false)]) {
      await tester.tap(find.text('등록'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(result, value);
    }
  });

  testWidgets('calendar memo can be added, opened, edited and deleted', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calendar = _MemoryCalendar();
    addTearDown(calendar.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              HomeCalendar(
                calendar: calendar,
                attendance: const {},
                onAttend: null,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('메모 추가');
    await tester.enterText(find.byType(TextFormField).first, '준비물');
    await tap('저장');
    await tap('준비물');
    await tester.enterText(find.byType(TextFormField).first, '개인 준비물');
    await tap('저장');
    expect(find.text('준비물'), findsNothing);
    await tap('개인 준비물');
    await tap('삭제');
    await tap('삭제');
    expect(calendar.entries, isEmpty);
    expect(find.text('등록된 일정이 없어요.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _MemoryCalendar extends RallyCalendar {
  _MemoryCalendar() : super(guest: true, memberId: '');

  final _saved = <String, CalendarEntry>{};

  @override
  Future<void> load() async {}

  @override
  Iterable<CalendarEntry> get entries => _saved.values;

  @override
  Future<void> save(CalendarEntry entry) async {
    _saved[entry.id] = entry;
    notifyListeners();
  }

  @override
  Future<void> addMatch(
    int id,
    Map<String, dynamic> match,
    CalendarKind kind,
  ) => save(
    CalendarEntry(
      id: 'match:$id',
      kind: kind,
      day: DateTime.parse((match['matchDate'] as String).substring(0, 10)),
      title: match['title'] as String,
    ),
  );

  @override
  Future<void> remove(String id) async {
    _saved.remove(id);
    notifyListeners();
  }
}
