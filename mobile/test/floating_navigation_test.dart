import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/main.dart';
import 'package:rally_mobile/screens/analysis_tab.dart';

void main() {
  for (final width in [320.0, 900.0]) {
    testWidgets('Floating navigation works at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: RallyScreen()));
      await tester.pumpAndSettle();

      final nav = find.byKey(const ValueKey('rally-floating-nav'));
      final navRect = tester.getRect(nav);
      expect(navRect.left, greaterThanOrEqualTo(14));
      expect(navRect.right, lessThanOrEqualTo(width - 14));
      expect(navRect.width, lessThanOrEqualTo(532));
      expect(navRect.bottom, lessThanOrEqualTo(708));
      for (var i = 0; i < 5; i++) {
        expect(find.byKey(ValueKey('rally-nav-$i')), findsOneWidget);
      }

      await tester.tap(find.byKey(const ValueKey('rally-nav-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        find.byKey(const ValueKey('rally-shuttle-flight')),
        findsOneWidget,
      );
      expect(find.byType(AnalysisTab), findsOneWidget);

      // A second selection during flight should redirect the shuttle.
      await tester.tap(find.byKey(const ValueKey('rally-nav-0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        find.byKey(const ValueKey('rally-shuttle-flight')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rally-shuttle-flight')), findsNothing);
      expect(find.byType(AnalysisTab), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
