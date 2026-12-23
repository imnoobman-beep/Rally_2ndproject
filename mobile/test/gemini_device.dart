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
  for (var i = 0; i < 120; i++) {
    final x = (i % 10 - 5).abs() * (i < 60 ? .20 : .12);
    t.poses[i] = {
      1: [25.0, 8.0, 1.35],
    };
    t.frames.add({1: Offset(1 + x, 9), 2: Offset(3.28 + x, 9)});
  }
  final chat = CoachChat(MovementCoach(t, PlayerReport(t, 1)));
  for (final q in ['내가 두 발을 얼마나 벌리고 있어? 무릎과 상체는 어때?', '그걸 혼자 연습하려면 어떻게 해?']) {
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
