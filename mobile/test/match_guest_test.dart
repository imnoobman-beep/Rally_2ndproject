import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/match_tab.dart';

void main() {
  for (final button in ['새 경기 등록', '지도 보기']) {
    testWidgets('guest sees login notice on $button', (t) async {
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: MatchTab(guest: true))),
      ));
      await t.ensureVisible(find.text(button));
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      expect(find.text('로그인 후 이용할 수 있어요.'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });
  }
}
