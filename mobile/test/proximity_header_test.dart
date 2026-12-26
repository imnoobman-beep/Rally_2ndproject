import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart';
import 'package:rally_mobile/screens/club_proximity_widgets.dart';
import 'package:rally_mobile/services/auth_service.dart';

void main() {
  tearDown(() => AuthService.currentUser = null);

  for (final role in ['USER', 'ADMIN']) {
    testWidgets('$role 상단에서 블루투스 아이콘이 내 프로필 바로 왼쪽에 있다', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AuthService.currentUser = {'id': 'header-$role', 'role': role};
      await tester.pumpWidget(const MaterialApp(home: RallyScreen()));
      await tester.pump();
      final bluetooth = tester.getRect(find.byType(ProximityHeaderButton));
      final profile = tester.getRect(find.byTooltip('내 프로필'));
      // 사이에 다른 아이콘이 들어갈 틈이 없습니다.
      expect(profile.left - bluetooth.right, inInclusiveRange(-1, 8));
      expect(bluetooth.center.dy, closeTo(profile.center.dy, 1));
      expect(find.byIcon(Icons.bluetooth_disabled), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 20));
    });
  }

  testWidgets('게스트에게는 블루투스 아이콘이 없다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RallyScreen(guest: true)));
    await tester.pump();
    expect(find.byTooltip('내 프로필'), findsOneWidget);
    expect(find.byType(ProximityHeaderButton), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 20));
  });
}
