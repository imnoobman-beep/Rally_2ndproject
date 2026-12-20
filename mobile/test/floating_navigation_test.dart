import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/main.dart';
import 'package:rally_mobile/screens/analysis_tab.dart';

void main() {
  testWidgets('Swipe follows the finger and stays in sync with menu taps', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: RallyScreen()));
    await tester.pumpAndSettle();

    final pageView = find.byKey(const ValueKey('rally-page-view'));
    final flight = find.byKey(const ValueKey('rally-shuttle-flight'));
    final controller = tester.widget<PageView>(pageView).controller!;
    bool selected(int index) =>
        tester
            .widget<Semantics>(
              find
                  .ancestor(
                    of: find.byKey(ValueKey('rally-nav-$index')),
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is Semantics &&
                          widget.properties.button == true,
                    ),
                  )
                  .first,
            )
            .properties
            .selected ==
        true;

    // 홈 → 경기: 손가락을 누른 상태에서 화면과 셔틀콕이 동시에 이동합니다.
    final rect = tester.getRect(pageView);
    final gesture = await tester.startGesture(
      Offset(rect.right - 35, rect.center.dy),
    );
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-260, 0));
    await tester.pump();
    expect(controller.page, greaterThan(0));
    expect(controller.page, lessThan(1));
    expect(flight, findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(1, 0.001));
    expect(selected(1), isTrue);
    expect(flight, findsNothing);

    // 작은 반대 방향 움직임은 취소하고 현재 메뉴를 유지합니다.
    final cancel = await tester.startGesture(
      Offset(rect.left + 40, rect.center.dy),
    );
    await cancel.moveBy(const Offset(35, 0));
    await tester.pump();
    await cancel.moveBy(const Offset(45, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await cancel.cancel();
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(1, 0.001));
    expect(selected(1), isTrue);

    // 버튼으로 이동한 다음 다시 반대 방향으로 스와이프할 수 있습니다.
    await tester.tap(find.byKey(const ValueKey('rally-nav-2')));
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(2, 0.001));
    expect(selected(2), isTrue);
    expect(find.byType(AnalysisTab), findsOneWidget);
    await tester.dragFrom(
      Offset(rect.left + 35, rect.center.dy),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(1, 0.001));
    expect(selected(1), isTrue);
    expect(tester.takeException(), isNull);
  });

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
