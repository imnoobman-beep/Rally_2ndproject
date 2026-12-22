import 'package:rally_mobile/widgets/growth_radar.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/gemini_coach.dart';
import 'package:rally_mobile/services/match_growth.dart';
import 'package:rally_mobile/widgets/growth_panel.dart';

class MemoryBox extends Fake implements LazyBox<String> {
  final data = <String, String>{};
  final rows = <String, int>{};
  void matchData(int n, int mode, int player, double y) {
    final k = jsonEncode([
      1700000000000000 + n * 86400000000,
      mode,
      6000,
      '',
      'near',
    ]);
    rows[k] = player;
    data[k] = jsonEncode({
      'players': {'guest': player},
      'frames': [
        250,
        for (int i = 0; i < 24; i++)
          [
            [player, 2.0, y],
          ],
      ],
    });
  }

  @override
  Future<String?> get(dynamic key, {String? defaultValue}) async => data[key];
}

void main() {
  test(
    'radar keeps missing data distinct from zero and uses mode specific axes',
    () {
      expect(GrowthRadar.axes(true), hasLength(6));
      expect(GrowthRadar.axes(false), hasLength(5));
      expect(GrowthRadar.fraction(null, 1), isNull);
      expect(GrowthRadar.fraction(0, 0), 0);
      expect(GrowthRadar.fraction(30, 60), 0.5);
    },
  );
  test('normalize by observed intervals and omit weak or sparse returns', () {
    MatchGrowth? sample(int frames) {
      final t = CourtTracker(1, nearOnly: true);
      for (int i = 0; i < frames; i++) {
        t.frames.add({1: Offset(2 + (i % 2) * .25, 9)});
      }
      return MatchGrowth.fromTracker('private', t, 1);
    }

    expect(sample(4), isNull);
    expect(sample(24)!.metrics['분당 이동거리'], closeTo(60, 0.01));
    expect(sample(100)!.metrics['분당 이동거리'], closeTo(60, 0.01));
    expect(sample(100)!.metrics.containsKey('중앙 복귀'), false);
  });
  test('only selected player facts reach Gemini', () async {
    final box = MemoryBox()
      ..matchData(3, 2, 2, 8)
      ..matchData(2, 2, 1, 12);
    final games = await MatchGrowth.load(box, box.rows);
    expect(games.first.metrics['전위 비중'], 100);
    expect(games.last.metrics['후위 비중'], 100);
    expect(games.first.compare(games.last), contains('늘었어요'));
    GeminiCoach.mockSend = (s) async {
      expect(s, isNot(contains('170000')));
      expect(s, isNot(contains('frames')));
      expect(jsonDecode(s)['이전 영상']['후위 비중'], '100.0 %');
      return 'ok';
    };
    addTearDown(() => GeminiCoach.mockSend = null);
    expect(await GeminiCoach.growth(games.first, games.last), 'ok');
  });
  testWidgets('empty history shows an unfilled radar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GrowthPanel(box: MemoryBox(), rows: const {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final radar = tester.widget<GrowthRadar>(find.byType(GrowthRadar));
    expect(radar.current, isNull);
    expect(radar.previous, isNull);
    expect(find.text('—'), findsWidgets);
  });
  testWidgets('one short singles video still shows the radar', (tester) async {
    final box = MemoryBox()..matchData(1, 1, 1, 8);
    final key = box.rows.keys.single;
    box.data[key] = jsonEncode({
      'players': {'guest': 1},
      'frames': [
        250,
        [
          [1, 2.0, 8.0],
        ],
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GrowthPanel(box: box, rows: box.rows),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final radar = tester.widget<GrowthRadar>(find.byType(GrowthRadar));
    expect(GrowthRadar.axes(radar.current!.doubles), hasLength(5));
    expect(radar.current!.metrics['전위 비중'], 100);
    expect(radar.current!.metrics['분당 이동거리'], isNull);
    expect(radar.previous, isNull);
  });
  testWidgets('mode and history selection stay separate on a phone', (
    tester,
  ) async {
    final b = MemoryBox()
      ..matchData(3, 2, 2, 8)
      ..matchData(2, 1, 1, 9)
      ..matchData(1, 2, 1, 12);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 300,
              child: GrowthPanel(box: b, rows: b.rows),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('늘었어요'), findsOneWidget);
    final radar = find.byType(GrowthRadar);
    expect(tester.widget<GrowthRadar>(radar).previous, isNotNull);
    final gap = find.descendant(of: radar, matching: find.text('파트너 간격'));
    await tester.ensureVisible(gap);
    await tester.pumpAndSettle();
    await tester.tap(gap);
    await tester.pumpAndSettle();
    expect(tester.widget<GrowthRadar>(radar).selected, '파트너 간격');
    await tester.ensureVisible(find.text('#1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('첫 번째 기록'), findsOneWidget);
    await tester.ensureVisible(find.text('단식 1개'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('단식 1개'));
    await tester.pumpAndSettle();
    expect(find.textContaining('하나 더 저장'), findsOneWidget);
    expect(find.text('AI 코치에게 두 영상 비교 받기'), findsNothing);
  });
}
