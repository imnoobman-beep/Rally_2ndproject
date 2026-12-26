import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import '../services/social_login.dart'
    if (dart.library.js_interop) '../services/social_login_web.dart';

import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import 'join_screen.dart';
import 'admin_member_screen.dart';

class LoginScreen extends StatefulWidget {
  final WidgetBuilder homeBuilder;
  final WidgetBuilder guestBuilder;

  const LoginScreen({
    super.key,
    required this.homeBuilder,
    required this.guestBuilder,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const Color _cream = RallyDesign.background;

  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _pwCtrl = TextEditingController();

  bool _loading = false;

  void _goHome() {
    // Existing normal home route is preserved. Only an admin gets the
    // additional admin page above it, so Back returns to the original home.
    final navigator = Navigator.of(context);
    navigator.pushReplacement(MaterialPageRoute(builder: widget.homeBuilder));
    if (AuthService.isAdmin) {
      navigator.push(
        MaterialPageRoute(builder: (_) => const AdminMemberScreen()),
      );
    }
  }

  Future<void> _loginWithPassword() async {
    final id = _idCtrl.text.trim();
    final pw = _pwCtrl.text.trim();
    if (id.isEmpty || pw.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('아이디와 비밀번호를 입력하세요.')));
      return;
    }

    setState(() => _loading = true);
    final res = await AuthService.login(id: id, pw: pw);
    if (!mounted) return;
    setState(() => _loading = false);

    if (res['success'] == true) {
      _goHome();
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(res['message'] ?? '로그인에 실패했습니다.')));
    }
  }

  void _startSocial(String provider) {
    if (!startSocialLogin(
      provider,
      _handleSocialCallback,
      onNativeStart: () {
        if (mounted) setState(() => _loading = true);
      },
      onNativeResult: (res) {
        if (!mounted) return;
        setState(() => _loading = false);
        if (res['success'] == true) {
          _goHome();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res['message'] ?? '소셜 로그인 실패')),
          );
        }
      },
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('앱에서는 아이디와 비밀번호로 로그인해 주세요.')),
      );
    }
  }

  Future<void> _handleSocialCallback(
    String id,
    String name,
    String provider,
  ) async {
    setState(() => _loading = true);
    final res = await AuthService.socialLogin(
      id: id,
      name: name,
      provider: provider,
    );
    if (!mounted) return;
    setState(() => _loading = false);

    if (res['success'] == true) {
      _goHome();
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res['message'] ?? '소셜 로그인 실패')));
    }
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Localizations(
      locale: const Locale('en', 'US'),
      delegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      child: Scaffold(
        backgroundColor: _cream,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'RALLY',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.titleSize,
                      fontWeight: AppText.titleWeight,
                      color: RallyDesign.green,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '배드민턴 매칭 & 코트 커뮤니티',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.detailSize,
                      fontWeight: AppText.detailWeight,
                      color: RallyDesign.muted,
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _idCtrl,
                    decoration: InputDecoration(
                      labelText: '아이디 (예: admin)',
                      filled: true,
                      fillColor: RallyDesign.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _pwCtrl,
                    obscureText: true,
                    onSubmitted: (_) => _loginWithPassword(),
                    decoration: InputDecoration(
                      labelText: '비밀번호',
                      filled: true,
                      fillColor: RallyDesign.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: RallyDesign.lime,
                        foregroundColor: RallyDesign.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _loading ? null : _loginWithPassword,
                      child: _loading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              '로그인',
                              style: TextStyle(
                                fontFamily: AppText.family,
                                fontSize: AppText.itemSize,
                                fontWeight: AppText.itemWeight,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _loading
                        ? null
                        : () {
                            FocusScope.of(context).unfocus();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: widget.guestBuilder),
                            );
                          },
                    icon: const Icon(Icons.person_outline),
                    label: const Text('게스트로 시작하기'),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const JoinScreen()),
                      );
                    },
                    child: const Text(
                      '계정이 없으신가요? 회원가입',
                      style: TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.itemSize,
                        fontWeight: AppText.itemWeight,
                        color: RallyDesign.green,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '소셜 계정으로 간편 로그인',
                          style: TextStyle(
                            fontFamily: AppText.family,
                            fontSize: AppText.detailSize,
                            fontWeight: AppText.detailWeight,
                            color: RallyDesign.muted,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFEE500),
                        foregroundColor: Colors.black87,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _loading ? null : () => _startSocial('KAKAO'),
                      child: const Text(
                        '카카오로 로그인',
                        style: TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.itemSize,
                          fontWeight: AppText.itemWeight,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF03C75A),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _loading ? null : () => _startSocial('NAVER'),
                      child: const Text(
                        '네이버로 로그인',
                        style: TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.itemSize,
                          fontWeight: AppText.itemWeight,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black87,
                        side: const BorderSide(color: Colors.black26),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _loading ? null : () => _startSocial('GOOGLE'),
                      child: const Text(
                        'Google 계정으로 로그인',
                        style: TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.itemSize,
                          fontWeight: AppText.itemWeight,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
