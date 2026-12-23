import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/player_report.dart';
import 'package:rally_mobile/widgets/player_report_card.dart';

void main() {
  testWidgets('near-only excludes opponents and keeps compact IDs', (t) async {
    for (final size in [1, 2]) {
      final tracker = CourtTracker(size, nearOnly: true);
      tracker.add(const [Offset(1, 1), Offset(2, 6.69)]);
      expect(tracker.frames.single, isEmpty);
      tracker.add([
        const Offset(1, 1),
        const Offset(1, 8),
        if (size == 2) const Offset(4, 12),
      ]);
      expect(tracker.frames.last.keys.toList(), [1, if (size == 2) 2]);
      final first = PlayerReport(tracker, 1);
      expect(first.far, false);
      expect(first.counts, [1, 0, 0]);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PlayerReportCard(
                key: ObjectKey(tracker),
                tracker: tracker,
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ChoiceChip), findsNWidgets(size));
      expect(find.textContaining('먼 쪽'), findsNothing);
    }
  });
  test('distance skips gaps and jumps', () {
    final t = CourtTracker(1);
    for (final x in [0.0, 1.0, null, 3.0, 6.1]) {
      t.frames.add({if (x != null) 1: Offset(x, 0)});
    }
    final r = PlayerReport(t, 1);
    expect(r.meters, 1);
    expect(r.jump, true);
    expect(r.eligible, false);
    expect(r.bins.last, 1);
    expect(r.counts, [0, 0, 4]);
  });
  test('coaching uses sustained coverage and excludes off court samples', () {
    final t = CourtTracker(1);
    for (int i = 0; i < 25; i++) {
      t.frames.add({1: Offset(i < 20 ? 3 : -1, 6), 2: const Offset(3, 7.4)});
    }
    final r = PlayerReport(t, 1);
    expect(r.eligible, true);
    expect(r.observed, 20);
    expect(r.share(0), 1);
    expect(r.bins.indexOf(20), PlayerReport(t, 2).bins.indexOf(25));
    t.frames.add({});
    expect(PlayerReport(t, 1).eligible, false);
  });
  testWidgets('doubles report switches players', (tester) async {
    final t = CourtTracker(2);
    for (int i = 0; i < 20; i++) {
      t.frames.add({1: const Offset(1, 6), 4: const Offset(4, 13)});
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: PlayerReportCard(tracker: t)),
        ),
      ),
    );
    expect(find.textContaining('네트 쪽에서 가장 오래'), findsOneWidget);
    await tester.tap(find.text('P4'));
    await tester.pumpAndSettle();
    expect(find.textContaining('코트 뒤쪽에서 가장 오래'), findsOneWidget);
    await tester.tap(find.text('P2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('기록되지'), findsOneWidget);
  });
}
