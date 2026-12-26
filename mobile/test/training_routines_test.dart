import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:rally_mobile/design/rally_theme.dart';
import 'package:rally_mobile/screens/mypage_tab.dart';
import 'package:rally_mobile/services/mypage_store.dart';
import 'package:rally_mobile/services/practice_training.dart';
import 'package:rally_mobile/services/rally_calendar.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

const _warmup = PracticeTraining(
  id: '1',
  title: '어깨 준비 체조',
  kind: TrainingKind.warmup,
  level: TrainingLevel.beginner,
  steps: [(title: '팔 돌리기', minutes: 5, cooldown: false)],
);

const _routine = PracticeTraining(
  id: '2',
  title: '초급 코트 루틴',
  kind: TrainingKind.routine,
  level: TrainingLevel.beginner,
  steps: [
    (title: '그립과 서비스', minutes: 5, cooldown: false),
    (title: '정리 스트레칭', minutes: 3, cooldown: true),
  ],
);

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  test(
    'routine data round trips and recommendations are stable for the day',
    () {
      final restored = PracticeTraining.parse(
        id: _routine.id,
        title: _routine.title,
        kind: _routine.kind,
        body: _routine.encode(),
      );
      expect(restored?.minutes, 5);
      expect(restored?.cooldownMinutes, 3);
      expect(
        PracticeTraining.parse(
          id: '3',
          title: '구 전술',
          kind: TrainingKind.routine,
          body: '내용',
        ),
        isNull,
      );
      final day = DateTime(2026, 12, 26, 20);
      expect(dailyPracticeTraining([_routine, _warmup], day), [
        _warmup,
        _routine,
      ]);
    },
  );

  testWidgets(
    'practice add keeps the record form and opens published warmups and routines',
    (t) async {
      final folder = Directory.systemTemp.createTempSync('rally-practice');
      final previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPaths(folder.path);
      final calendar = RallyCalendar(guest: true, memberId: '');
      addTearDown(() async {
        calendar.dispose();
        await Hive.close();
        PathProviderPlatform.instance = previousPaths;
        await folder.delete(recursive: true);
      });
      final box = await openMyPageStore('');
      await box.put('plans', [
        {'title': '보존할 구 일정'},
      ]);
      var reads = 0;
      Future<List<PracticeTraining>> load() => http.runWithClient(
        loadPracticeTraining,
        () => MockClient((request) async {
          expectSync(request.url.path, endsWith('/practice-training'));
          reads++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                for (final item in [_routine, _warmup])
                  {
                    'id': item.id,
                    'kind': item.kind.wire,
                    'title': item.title,
                    'detail': item.encode(),
                  },
              ]),
            ),
            200,
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
          );
        }),
      );

      await t.pumpWidget(
        MaterialApp(
          theme: RallyDesign.theme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MyPageTab(
                calendar: calendar,
                guest: true,
                loadTraining: load,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('목표 연습과 참가 예정'), findsNothing);
      final practice = find.text('개인 연습 기록');
      await t.ensureVisible(practice);
      await t.tap(practice);
      await t.pumpAndSettle();
      final summary = find.text('오늘의 추천 루틴');
      await t.scrollUntilVisible(
        summary,
        110,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(summary, findsOneWidget);
      await t.tap(find.text('연습 기록 추가'));
      await t.pumpAndSettle();
      expect(find.text('연습 제목'), findsOneWidget);

      await t.tap(find.text('준비 운동'));
      await t.pumpAndSettle();
      expect(find.text('1. 팔 돌리기'), findsOneWidget);
      await t.tap(find.text('훈련 루틴'));
      await t.pumpAndSettle();
      expect(find.text('1. 그립과 서비스'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('정리 스트레칭'),
        90,
        scrollable: find.descendant(
          of: find.byType(BottomSheet).last,
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('정리 스트레칭'), findsOneWidget);
      await t.tap(find.text('루틴 시작'));
      await t.pumpAndSettle();
      await t.tap(find.text('다음 단계'));
      await t.pumpAndSettle();
      expect(find.text('완료'), findsOneWidget);
      expect(reads, 1);
      expect(box.get('plans'), isNotEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
