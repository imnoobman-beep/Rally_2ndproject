import 'dart:convert';
import 'dart:io';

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
    for (int i = 1; i <= 2; i++) {
      final sw = Stopwatch()..start();
      final answer = await LocalCoach.generate(
        MovementCoach(t, PlayerReport(t, i)),
        install: false,
      );
      debugPrint(
        'LLM_RESULT $i ${sw.elapsedMilliseconds} ${answer.replaceAll("\n", " ")}',
      );
    }
  } catch (e) {
    debugPrint('LLM_ERROR $e');
  }
}
