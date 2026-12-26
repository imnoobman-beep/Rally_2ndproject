// 별도 테스트 진입점. 기존 main.dart에는 연결하지 않는다.
import 'package:material_ui/material_ui.dart';

import 'admin/admin_page.dart';
import 'admin/admin_repository.dart';
import 'theme/app_text.dart';

void main() => runApp(AdminPreviewApp(repository: DemoAdminRepository()));

class AdminPreviewApp extends StatelessWidget {
  const AdminPreviewApp({super.key, required this.repository});
  final AdminRepository repository;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RALLY ADMIN · 테스트',
    debugShowCheckedModeBanner: false,
    theme: AppText.theme(
      ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: adminForest,
          primary: adminForest,
        ),
        scaffoldBackgroundColor: adminCream,
        cardTheme: const CardThemeData(elevation: 0, color: Colors.white),
      ),
    ),
    home: RallyAdminPage(repository: repository),
  );
}
