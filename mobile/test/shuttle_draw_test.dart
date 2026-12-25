import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/shuttle_draw.dart';
import 'package:rally_mobile/widgets/shuttle_icon.dart';

void main() {
  testWidgets('the shuttle points at the highlighted first server', (t) async {
    t.view.physicalSize = const Size(375, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ShuttleDraw()));
    for (var spin = 0; spin < 4; spin++) {
      final button = find.byType(FilledButton);
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      final wheel = t.widget<ShuttleWheel>(find.byType(ShuttleWheel));
      final turn = t
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byType(ShuttleIcon),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform;
      // 연두색 깃털(위쪽)이 회전한 뒤 향하는 방향
      final x = -turn.entry(0, 1), y = -turn.entry(1, 1);
      final expected = const [(0, -1), (1, 0), (0, 1), (-1, 0)][wheel.winner!];
      expect(x, closeTo(expected.$1, .001));
      expect(y, closeTo(expected.$2, .001));
      expect(find.text('첫 서브  ·  선수 ${wheel.winner! + 1}'), findsOneWidget);
      expect(find.text('VS'), findsOneWidget);
    }
  });
}
