// Flutter 없이 저장소의 기본 동작을 검사한다.
import 'package:rally_mobile/admin/admin_models.dart';
import 'package:rally_mobile/admin/admin_repository.dart';

void check(bool okay, String message) {
  if (!okay) throw StateError(message);
}

Future<void> main() async {
  final repo = DemoAdminRepository();
  final members = await repo.list(AdminKind.member);
  await repo.save(members.first.copyWith(status: 'SUSPENDED'));
  check(
    (await repo.list(AdminKind.member)).first.status == 'SUSPENDED',
    'member',
  );
  var blocked = false;
  try {
    await repo.save(members.last.copyWith(role: 'USER'));
  } on StateError {
    blocked = true;
  }
  check(blocked, 'protect admin');
  final notice = await repo.create(AdminKind.notice, 'test', 'body');
  await repo.save(notice.copyWith(status: 'PUBLISHED'));
  check(
    (await repo.list(AdminKind.notice)).last.status == 'PUBLISHED',
    'notice',
  );
  check((await repo.retryAnalysis('AI-001')).status == 'PENDING', 'retry');
  await repo.resolveLog((await repo.logs(audit: false)).first);
  check((await repo.logs(audit: false)).first.resolved, 'log');
  check((await repo.logs(audit: true)).length == 5, 'audit');
  check(
    (await DemoAdminRepository().list(AdminKind.member)).first.status ==
        'ACTIVE',
    'isolation',
  );
  print(
    'PASS: member, admin protection, notice, AI retry, log resolution, audit, isolation',
  );
}
