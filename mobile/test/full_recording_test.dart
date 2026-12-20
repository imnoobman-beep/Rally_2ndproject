import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/widgets/player_report_card.dart';
import 'package:rally_mobile/services/player_report.dart';
import 'package:rally_mobile/widgets/track_results.dart';

CourtTracker example() {
  final t = CourtTracker(1, nearOnly: true);
  for (int i = 0; i < 100; i++) {
    final moving = i >= 12 && i < 28 || i >= 68 && i < 84;
    final x = moving ? (i % 8 - 4).abs() * .55 : 2.2;
    t.frames.add({1: Offset(x, 10)});
  }
  return t;
}

void main() {
  test('ignore tracking gaps', () {
    final t = CourtTracker(1, nearOnly: true)
      ..frames.addAll([
        {1: const Offset(1, 10)},
        {},
        {1: const Offset(3, 10)},
      ]);
    expect(PlayerReport(t, 1).meters, 0);
  });
  testWidgets('full recording includes pauses without rally controls', (
    tester,
  ) async {
    final tracker = example();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackResults(tracker: tracker, durationMs: 25000),
          ),
        ),
      ),
    );
    expect(find.textContaining('랠리'), findsNothing);
    expect(
      tester.widget<PlayerReportCard>(find.byType(PlayerReportCard)).tracker,
      same(tracker),
    );
    expect(find.textContaining('전체 영상 · 분석 시간 25.0초'), findsOneWidget);
  });
}
