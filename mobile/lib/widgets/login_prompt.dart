import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../screens/login_screen.dart';
import '../services/auth_service.dart';

/// 로그인 화면으로 이동합니다. 만료된 로그인 정보도 함께 지웁니다.
void openLogin(BuildContext context) {
  if (!context.mounted) return;
  AuthService.currentUser = null;
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
    MaterialPageRoute<void>(
      builder: (_) => LoginScreen(
        homeBuilder: (_) => const RallyScreen(),
        guestBuilder: (_) => const RallyScreen(guest: true),
      ),
    ),
    (_) => false,
  );
}

/// 다시 시도해도 해결되지 않는 로그인 필요 안내.
class LoginPrompt extends StatelessWidget {
  const LoginPrompt(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(message, textAlign: TextAlign.center),
      TextButton(
        onPressed: () => openLogin(context),
        child: const Text('로그인하기'),
      ),
    ],
  );
}
