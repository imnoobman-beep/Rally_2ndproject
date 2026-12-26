import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  static const Color lime = Color(0xffd5f347);
  static const Color cream = RallyDesign.background;
  static const Color sand = RallyDesign.surface;

  // 필수 입력 컨트롤러
  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _pwCtrl = TextEditingController();
  final TextEditingController _pwCheckCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();

  // 선택 입력 컨트롤러
  final TextEditingController _nicknameCtrl = TextEditingController();
  final TextEditingController _birthDateCtrl = TextEditingController();
  final TextEditingController _postcodeCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _detailAddressCtrl = TextEditingController();
  final TextEditingController _introCtrl = TextEditingController();

  final List<String> _interestOptions = [
    '단식',
    '남자복식',
    '여자복식',
    '혼합복식',
    '초심탈출',
    '대회준비',
  ];
  final Set<String> _selectedInterests = {};

  bool _loading = false;

  Future<void> _pickBirthDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 1, 1),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _birthDateCtrl.text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _submit() async {
    final id = _idCtrl.text.trim();
    final pw = _pwCtrl.text.trim();
    final pwCheck = _pwCheckCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (id.isEmpty || pw.isEmpty || name.isEmpty || email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('아이디, 비밀번호, 이름, 이메일은 필수입니다.')),
      );
      return;
    }

    if (pw != pwCheck) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('비밀번호가 일치하지 않습니다.')));
      return;
    }

    if (!RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$')
        .hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('올바른 이메일 형식(예: id@domain.com)을 입력해주세요.')),
      );
      return;
    }

    setState(() => _loading = true);
    final res = await AuthService.join(
      id: id,
      pw: pw,
      name: name,
      email: email,
      nickname: _nicknameCtrl.text.trim(),
      birthDate: _birthDateCtrl.text.trim(),
      postcode: _postcodeCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      detailAddress: _detailAddressCtrl.text.trim(),
      interests: _selectedInterests.join(', '),
      intro: _introCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _loading = false);

    if (res['success'] == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('회원가입이 완료되었습니다. 로그인해주세요.')));
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['message'] ?? '회원가입에 실패했습니다.')),
      );
    }
  }

  InputDecoration _inputStyle(
    String label, {
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: RallyDesign.surface,
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _pwCtrl.dispose();
    _pwCheckCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _nicknameCtrl.dispose();
    _birthDateCtrl.dispose();
    _postcodeCtrl.dispose();
    _addressCtrl.dispose();
    _detailAddressCtrl.dispose();
    _introCtrl.dispose();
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
        backgroundColor: cream,
        appBar: AppBar(
          backgroundColor: cream,
          foregroundColor: RallyDesign.text,
          title: const Text(
            '회원가입',
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.titleSize,
              fontWeight: AppText.titleWeight,
            ),
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '기본 정보 (필수)',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.subtitleSize,
                      fontWeight: AppText.subtitleWeight,
                      color: RallyDesign.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _idCtrl,
                    decoration: _inputStyle('아이디 *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pwCtrl,
                    obscureText: true,
                    decoration: _inputStyle('비밀번호 *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pwCheckCtrl,
                    obscureText: true,
                    decoration: _inputStyle('비밀번호 확인 *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameCtrl,
                    decoration: _inputStyle('이름 *'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: _inputStyle('이메일 *', hint: 'id@domain.com'),
                  ),

                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 12),
                  const Text(
                    '추가 상세 정보 (선택 — 비워두셔도 가입됩니다)',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.subtitleSize,
                      fontWeight: AppText.subtitleWeight,
                      color: RallyDesign.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nicknameCtrl,
                    decoration: _inputStyle('닉네임', hint: '미입력 시 이름이 사용됩니다'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _birthDateCtrl,
                    readOnly: true,
                    onTap: _pickBirthDate,
                    decoration: _inputStyle(
                      '생년월일',
                      hint: '터치하여 날짜 선택',
                      suffixIcon: _birthDateCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () =>
                                  setState(() => _birthDateCtrl.clear()),
                            )
                          : const Icon(
                              Icons.calendar_today,
                              color: RallyDesign.green,
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _postcodeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _inputStyle('우편번호'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _addressCtrl,
                          decoration: _inputStyle('기본 주소'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _detailAddressCtrl,
                    decoration: _inputStyle('상세 주소'),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '관심분야',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.subtitleSize,
                      fontWeight: AppText.subtitleWeight,
                      color: RallyDesign.green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _interestOptions.map((item) {
                      final selected = _selectedInterests.contains(item);
                      return FilterChip(
                        label: Text(
                          item,
                          style: TextStyle(
                            fontFamily: AppText.family,
                            fontSize: AppText.itemSize,
                            fontWeight: AppText.itemWeight,
                            color: selected
                                ? RallyDesign.ink
                                : RallyDesign.text,
                          ),
                        ),
                        selected: selected,
                        selectedColor: lime,
                        backgroundColor: sand,
                        onSelected: (val) {
                          setState(() {
                            if (val) {
                              _selectedInterests.add(item);
                            } else {
                              _selectedInterests.remove(item);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _introCtrl,
                    maxLines: 3,
                    decoration: _inputStyle('자기소개', hint: '구력, 주 활동 지역 등'),
                  ),
                  const SizedBox(height: 24),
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
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              '가입 완료',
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
