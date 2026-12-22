import 'dart:convert';
import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart' show Hive;
import 'package:rally_mobile/services/guest_records.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/coach_chat.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/gemini_coach.dart';
import 'package:rally_mobile/services/movement_coach.dart';
import 'package:rally_mobile/services/player_report.dart';

CoachChat chat(CourtTracker t) =>
    CoachChat(MovementCoach(t, PlayerReport(t, 1)));
void main() {
  test(
    'pose samples stay with selected player after save and reload',
    () async {
      final t = CourtTracker(2, nearOnly: true);
      final court = CourtMap.fit(CourtMap.referencePoints(false))!;
      List<double> row(double x, double confidence) => [
        x,
        9,
        10,
        10,
        1,
        30,
        10,
        1,
        10,
        40,
        1,
        30,
        40,
        1,
        10,
        55,
        1,
        30,
        55,
        1,
        0,
        65,
        confidence,
        40,
        65,
        1,
      ];
      for (int i = 0; i < 40; i++) {
        final people = [row(1, 1), row(4, .1)];
        t.addSample(i.isEven ? people : people.reversed.toList(), court);
      }
      final id = t.frames.first.entries.firstWhere((e) => e.value.dx < 2).key;
      final dir = await Directory.systemTemp.createTemp('pose');
      Hive.init(dir.path);
      final box = await Hive.openLazyBox<String>('pose');
      addTearDown(() async {
        await box.close();
        await dir.delete(recursive: true);
      });
      final key = await GuestRecords.save(box, t, 10000, '');
      final saved = await GuestRecords.read(box, key);
      final c = CoachChat(MovementCoach(saved, PlayerReport(saved, id)));
      expect(c.coach.posture['양 무릎 굽힘'], startsWith('45.0°'));
      expect(c.coach.posture['상체 기울기'], startsWith('0.0°'));
      expect(c.coach.posture['스탠스 폭'], startsWith('2.00배'));
      expect(MovementCoach(saved, PlayerReport(saved, 3 - id)).posture.keys, [
        '상체 기울기',
      ]);
      expect(
        jsonDecode(GeminiCoach.request(c, '자세 수치 평가'))['자세 중앙값'],
        c.coach.posture,
      );
      expect(c.measured('자세 요약'), contains('어깨너비'));
      expect(c.measured('자세 요약'), isNot(contains('배')));
      final simple = jsonDecode(GeminiCoach.request(c, '내 자세 어때?'));
      expect(simple['영상 속 자세'], contains(contains('어깨너비')));
      expect(simple.containsKey('자세 중앙값'), false);
      saved.shuttle.add([
        [120, .1234567, .2345678, 1],
      ]);
      expect(
        MovementCoach(saved, PlayerReport(saved, 1)).flightSummary,
        isNull,
      );
      saved.shuttle.courtFiltered = true;
      final flight = CoachChat(MovementCoach(saved, PlayerReport(saved, id)));
      final message = GeminiCoach.request(flight, '셔틀콕 궤적은?');
      expect(message, contains('추정 궤적이 있음'));
      expect(message, isNot(contains('0.12초')));
      expect(message, isNot(contains('.1234567')));
      expect(GeminiCoach.request(flight, '자세 평가'), isNot(contains('셔틀콕 참고')));
      saved.poses.removeWhere((i, _) => i >= 11);
      expect(MovementCoach(saved, PlayerReport(saved, id)).posture, isEmpty);
    },
  );

  test(
    'quiet player and missing partner: no simulated direction or pair stats',
    () {
      final t = CourtTracker(2, nearOnly: true);
      for (int i = 0; i < 40; i++) {
        t.frames.add({1: Offset(1 + i % 2 * .04, 8)});
      }
      final c = chat(t), m = c.coach.details.metrics;
      expect(m['최고 속도'], '0.00 m/s');
      expect(m['방문 영역'], '1/9칸');
      expect(m.containsKey('왼쪽 · 오른쪽 이동'), false);
      expect(m.containsKey('파트너 동선 겹침 추정'), false);
      expect(c.measured('후반 속도'), contains('부족'));
    },
  );
  test(
    'direction, diagonal and joint zone duration, payload excludes raw samples',
    () {
      final t = CourtTracker(2, nearOnly: true);
      for (int i = 0; i < 24; i++) {
        final x = (i % 2) * .2;
        t.frames.add({1: Offset(.2 + x, 7.0 + x), 2: const Offset(1, 8)});
      }
      final c = chat(t), m = c.coach.details.metrics;
      expect(m['대각선 이동'], '100%');
      expect(m['왼쪽 · 오른쪽 이동'], '48% · 52%');
      expect(m['두 선수 동시 전위 · 후위'], '6.00초 · 0.00초');
      expect(m['파트너 동선 겹침 추정'], '6.00초');
      final payload = jsonDecode(GeminiCoach.request(c, '이동을 평가해줘')) as Map;
      expect(payload['이동 상세'], equals(m));
      expect(payload['이동 상세'].values.every((v) => v is String), true);
      expect(payload.keys, isNot(contains('frames')));
    },
  );
  test('tracking gaps and cuts reset motion history', () {
    final t = CourtTracker(1, nearOnly: true);
    for (int i = 0; i < 40; i++) {
      t.frames.add(i == 14 ? {} : {1: Offset(i < 15 || i >= 30 ? 1 : 4, 8)});
    }
    t.breaks.add(30);
    expect(chat(t).coach.details.metrics['최고 속도'], '0.00 m/s');
    t.breaks.clear();
    expect(
      jsonDecode(GeminiCoach.request(chat(t), '속도 분석')).containsKey('이동 상세'),
      false,
    );
  });
  test('speed changes counted once; first and last thirds', () {
    final t = CourtTracker(1, nearOnly: true);
    for (int i = 0; i < 90; i++) {
      final x = i < 30
          ? (i % 6 - 3).abs() * .25
          : i >= 42
          ? 3.0
          : i >= 38
          ? (i - 38) * .75
          : 0.0;
      t.frames.add({1: Offset(x, 10)});
    }
    final c = chat(t), m = c.coach.details.metrics;
    expect(m['최고 속도'], '3.00 m/s');
    expect(m['급가속 · 급정지 추정'], '1회 · 1회');
    expect(m['초반 → 후반 평균 속도'], '1.00 → 0.00 m/s');
    expect(m['초반 → 후반 활동 시간 비율'], '100% → 0%');
    expect(c.measured('초반 후반 속도 비교해줘'), isNull);
  });
  final file = Platform.environment['RALLY_CHECK'];
  if (file != null) {
    test('saved sample', () {
      final t = CourtTracker(2, nearOnly: true);
      for (final f in jsonDecode(File(file).readAsStringSync())) {
        t.frames.add({for (final p in f) p[0] as int: Offset(p[1], p[2])});
      }
      final m = chat(t).coach.details.metrics;
      expect(m, isNotEmpty);
      // ignore: avoid_print
      print('SAMPLE $m');
    });
  }
}
