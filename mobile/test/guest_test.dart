import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart' show RallyScreen;
import 'package:rally_mobile/screens/login_screen.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/guest_group_api.dart';

void main() {
  testWidgets('guest uses the existing navigation and exits', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          homeBuilder: (_) => throw StateError('member area'),
          guestBuilder: (_) => const RallyScreen(guest: true),
        ),
      ),
    );
    await t.ensureVisible(find.text('게스트로 시작하기'));
    await t.tap(find.text('게스트로 시작하기'));
    await t.pumpAndSettle();
    expect(find.text('게스트'), findsOneWidget);
    for (final label in ['홈', '경기', '영상분석', '모임', '마이페이지']) {
      expect(find.text(label), findsWidgets);
    }
    for (final label in ['경기', '모임', '영상분석']) {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }
    expect(find.text('영상 선택'), findsOneWidget);
    await t.tap(find.byTooltip('로그인 화면으로 돌아가기'));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
  test('offline group list', () async {
    expect(await const GuestGroupApi().list(), isEmpty);
  });
  test(
    'guest cannot access member activity or apply for recruitment',
    () async {
      const api = GuestGroupApi();
      final unauthorized = isA<GroupRequestException>().having(
        (error) => error.statusCode,
        'statusCode',
        401,
      );
      await expectLater(api.mine(), throwsA(unauthorized));
      await expectLater(api.apply(1), throwsA(unauthorized));
    },
  );
}
