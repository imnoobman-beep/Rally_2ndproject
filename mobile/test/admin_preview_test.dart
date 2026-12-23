import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/admin/admin_models.dart';
import 'package:rally_mobile/admin/admin_repository.dart';
import 'package:rally_mobile/admin_preview.dart';

void main() {
  test(
    'Demo actions update only the injected repository and create audit records',
    () async {
      final repo = DemoAdminRepository();
      final members = await repo.list(AdminKind.member);
      await repo.save(members.first.copyWith(status: 'SUSPENDED'));
      expect((await repo.list(AdminKind.member)).first.status, 'SUSPENDED');
      await expectLater(
        repo.save(members.last.copyWith(role: 'USER')),
        throwsStateError,
      );
      final notice = await repo.create(AdminKind.notice, '테스트 공지', '내용');
      expect(notice.status, 'DRAFT');
      await repo.save(notice.copyWith(status: 'PUBLISHED'));
      expect((await repo.list(AdminKind.notice)).last.status, 'PUBLISHED');
      expect((await repo.retryAnalysis('AI-001')).status, 'PENDING');
      await expectLater(repo.retryAnalysis('AI-001'), throwsStateError);
      final error = (await repo.logs(audit: false)).first;
      await repo.resolveLog(error);
      expect((await repo.logs(audit: false)).first.resolved, true);
      expect((await repo.logs(audit: true)).length, 5);
      expect(
        (await DemoAdminRepository().list(AdminKind.member)).first.status,
        'ACTIVE',
      );
    },
  );

  testWidgets(
    'Independent admin opens member screen, searches and opens details',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AdminPreviewApp(repository: DemoAdminRepository()),
      );
      await tester.pumpAndSettle();
      expect(find.text('테스트 모드 · 예시 데이터 / 실제 서버 및 DB 미연동'), findsOneWidget);
      final members = find.byKey(const ValueKey('admin-members'));
      await tester.scrollUntilVisible(
        members,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(members);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('admin-search')),
        'demo_user',
      );
      await tester.pumpAndSettle();
      expect(find.text('테스트 회원 A'), findsOneWidget);
      expect(find.text('테스트 회원 B'), findsNothing);
      await tester.tap(find.text('테스트 회원 A'));
      await tester.pumpAndSettle();
      expect(find.text('회원 상세'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
