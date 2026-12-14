import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';

class AdminMemberScreen extends StatefulWidget {
  const AdminMemberScreen({super.key});

  @override
  State<AdminMemberScreen> createState() => _AdminMemberScreenState();
}

class _AdminMemberScreenState extends State<AdminMemberScreen> {
  static const Color forest = Color(0xff123e2c);
  static const Color cream = Color(0xfffff9ec);
  static const Color sand = Color(0xfff1ead7);

  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await AuthService.fetchMembers();
    if (!mounted) return;
    setState(() {
      _members = list;
      _loading = false;
    });
  }

  Future<void> _toggleRole(Map<String, dynamic> member) async {
    final id = (member['id'] ?? '').toString();
    final currentRole = (member['role'] ?? 'USER').toString();
    final nextRole = currentRole == 'ADMIN' ? 'USER' : 'ADMIN';
    final ok = await AuthService.updateRole(id, nextRole);
    if (ok) _load();
  }

  Future<void> _delete(String id) async {
    final ok = await AuthService.deleteMember(id);
    if (ok) _load();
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
          foregroundColor: forest,
          title: const Text(
            '관리자 회원관리',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _members.length,
                itemBuilder: (context, index) {
                  final m = Map<String, dynamic>.from(_members[index]);
                  final id = (m['id'] ?? '').toString();
                  final name = (m['name'] ?? '').toString();
                  final role = (m['role'] ?? 'USER').toString();
                  final provider = (m['provider'] ?? 'LOCAL').toString();

                  return Card(
                    color: sand,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(
                        '$name ($id)',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text('가입경로: $provider · 권한: $role'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => _toggleRole(m),
                            child: Text(role == 'ADMIN' ? '일반전환' : '관리자지정'),
                          ),
                          if (id != AuthService.currentId)
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              onPressed: () => _delete(id),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
