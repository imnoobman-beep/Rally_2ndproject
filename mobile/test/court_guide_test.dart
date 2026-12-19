import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/widgets/court_guide.dart';
import 'package:rally_mobile/services/court_tracking.dart';

void main() {
  testWidgets('guide follows the selected court and next point', (t) async {
    for (final inner in [true, false]) {
      final points = CourtMap.referencePoints(inner);
      expect(points[0], inner ? const Offset(.46, 4.72) : Offset.zero);
      expect(points[2].dy, closeTo(inner ? 8.68 : 13.4, 1e-6));
      for (int i = 0; i <= 4; i++) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  child: CourtGuide(inner: inner, placed: i),
                ),
              ),
            ),
          ),
        );
        expect(find.textContaining(inner ? '서비스라인' : '모서리'), findsOneWidget);
        expect(
          find.textContaining(i < 4 ? '${i + 1}번 ·' : '드래그'),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      }
    }
  });
}
