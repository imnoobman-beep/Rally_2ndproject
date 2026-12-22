import 'package:material_ui/material_ui.dart';

import '../admin/admin_live_repository.dart';
import '../admin/admin_page.dart';
import '../services/auth_service.dart';

/// Existing main.dart route stays unchanged; use the live admin repository.
class AdminMemberScreen extends StatelessWidget {
  const AdminMemberScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('관리자')),
        body: const Center(child: Text('관리자 로그인이 필요합니다.')),
      );
    }
    return RallyAdminPage(repository: LiveAdminRepository());
  }
}
