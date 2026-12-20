import 'dart:convert';
import 'dart:io';

import 'package:rally_mobile/services/coach_chat.dart';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/player_report.dart';
import 'package:rally_mobile/services/movement_coach.dart';
import 'package:rally_mobile/services/local_coach.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('RALLY · AI 코치 테스트')),
    ),
  );
  try {
    final t = CourtTracker(2, nearOnly: true);
    final file = File(
      '${(await getTemporaryDirectory()).path}/coach-sample.json',
    );
    for (final f in jsonDecode(await file.readAsString())) {
      t.frames.add({for (final p in f) p[0] as int: Offset(p[1], p[2])});
    }
    debugPrint('LLM_STATUS ${await LocalCoach.status()}');
    final chat = CoachChat(MovementCoach(t, PlayerReport(t, 1)));
    for (final q in [
      '내 기록에서 개선할 점을 알려줘',
      '파트너와 간격을 어떻게 맞춰야 해?',
      '그걸 혼자 연습하려면 어떻게 해?',
    ]) {
      final sw = Stopwatch()..start();
      final answer = await chat.generate(q, install: false);
      chat.turns.add((question: q, answer: answer));
      debugPrint(
        'CHAT_RESULT ${sw.elapsedMilliseconds} ${answer.replaceAll("\n", " ")}',
      );
    }
  } catch (e) {
    debugPrint('LLM_ERROR $e');
  }
}
