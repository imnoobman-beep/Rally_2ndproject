import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:rally_mobile/main.dart' as rally;
import 'package:rally_mobile/services/coach_chat.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/gemini_coach.dart';
import 'package:rally_mobile/services/movement_coach.dart';
import 'package:rally_mobile/services/player_report.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  rally.main();
  if (!kDebugMode) return;
  final t = CourtTracker(2, nearOnly: true);
  for (var i = 0; i < 40; i++) {
    final x = (i % 10 - 5).abs() * .12;
    t.frames.add({1: Offset(1 + x, 9), 2: Offset(3.28 + x, 9)});
  }
  final chat = CoachChat(MovementCoach(t, PlayerReport(t, 1)));
  for (final q in ['파트너와 평균 간격을 그대로 유지해야 하나요?', '그걸 혼자 연습하려면 어떻게 해?']) {
    final sw = Stopwatch()..start();
    try {
      if (chat.measured(q) != null) throw StateError('Expected coaching');
      final a = await GeminiCoach.answer(chat, q);
      debugPrint(
        'RALLY_GEMINI ${sw.elapsedMilliseconds} ${a.replaceAll("\n", " ")}',
      );
      chat.turns.add((question: q, answer: a));
    } catch (e) {
      debugPrint('RALLY_GEMINI failed ${e.runtimeType}');
      break;
    }
  }
}
