import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/widgets/track_results.dart';

void main() {
  testWidgets('ten minute replay seeks and clamps without a linked video', (
    t,
  ) async {
    final tracker = CourtTracker(1, nearOnly: true);
    for (var i = 0; i < 2400; i++) {
      tracker.frames.add({1: Offset(i == 2399 ? 2 : 1, 10)});
    }
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackResults(tracker: tracker, durationMs: 600000),
          ),
        ),
      ),
    );
    expect(find.text('00:00 / 10:00'), findsOneWidget);
    await t.tap(find.byTooltip('10초 후'));
    await t.pump();
    expect(find.text('00:10 / 10:00'), findsOneWidget);
    final slider = t.widget<Slider>(find.byType(Slider).first);
    slider.onChanged!(600000);
    slider.onChangeEnd!(600000);
    await t.pump();
    expect(find.textContaining('가로 2.00'), findsOneWidget);
    await t.tap(find.byTooltip('10초 전'));
    await t.pump();
    expect(find.text('09:50 / 10:00'), findsOneWidget);
    expect(find.textContaining('가로 1.00'), findsOneWidget);
  });
}
