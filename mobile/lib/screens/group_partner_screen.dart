import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/group_client.dart';
import '../services/group_partner_api.dart';
import '../services/recruitment_api.dart';
import 'group_widgets.dart';
import 'group_recruitment_card.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class GroupPartnerScreen extends StatefulWidget {
  const GroupPartnerScreen({super.key, required this.api});
  final RecruitmentApi api;

  @override
  State<GroupPartnerScreen> createState() => _GroupPartnerScreenState();
}

class _GroupPartnerScreenState extends State<GroupPartnerScreen> {
  late final _partners = GroupPartnerApi(widget.api.transport);
  late Future<PartnerHome> _data = _partners.view();
  bool _matches = false;

  void _reload() {
    final request = _partners.view()..ignore();
    setState(() {
      _data = request;
    });
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecruitmentActivityScreen(api: widget.api, id: id),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _rematch(PartnerMatch match) async {
    final post = await Navigator.of(context).push<Recruitment>(
      MaterialPageRoute(builder: (_) => RecruitmentForm(api: widget.api)),
    );
    if (!mounted || post == null) return;
    var message = '${match.partner}님에게 새 모집을 알렸습니다. 상대가 신청하면 승인해 주세요.';
    try {
      await _partners.invite(match.post.id, post.id);
    } on GroupRequestException catch (error) {
      message = '모집은 등록했지만 알림을 보내지 못했습니다. ${error.message}';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    _reload();
  }

  Future<void> _edit(PartnerPreference preference) async {
    final data = await Navigator.of(context).push<PartnerHome>(
      MaterialPageRoute(
        builder: (_) =>
            _PartnerPreferences(api: _partners, initial: preference),
      ),
    );
    if (mounted && data != null) {
      setState(() {
        _data = Future.value(data);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('파트너 찾기')),
    body: SafeArea(
      child: GroupLoad(
        future: _data,
        retry: _reload,
        builder: (data) {
          final conditions = [
            if (data.preference.location.isNotEmpty) data.preference.location,
            if (data.preference.format.isNotEmpty)
              recruitmentFormats[data.preference.format] ??
                  data.preference.format,
            if (data.preference.period.isNotEmpty)
              clubPeriods[data.preference.period] ?? data.preference.period,
          ];
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('추천 모집'),
                    selected: !_matches,
                    onSelected: (_) => setState(() => _matches = false),
                  ),
                  ChoiceChip(
                    label: const Text('매칭 확정'),
                    selected: _matches,
                    onSelected: (_) => setState(() => _matches = true),
                  ),
                ],
              ),
              if (!_matches) ...[
                Card(
                  child: ListTile(
                    title: const Text('추천 조건'),
                    subtitle: Text(
                      conditions.isEmpty
                          ? '예정 일시가 빠른 순으로 표시'
                          : conditions.join(' · '),
                    ),
                    trailing: const Icon(Icons.tune),
                    onTap: () => _edit(data.preference),
                  ),
                ),
                if (data.suggestions.isEmpty)
                  const GroupEmpty('신청 가능한 파트너 모집이 없습니다.'),
                for (final suggestion in data.suggestions)
                  GroupRecruitmentCard(
                    post: suggestion.post,
                    note: suggestion.reasons.join(' · '),
                    onOpen: () => _open(suggestion.post.id),
                  ),
              ] else ...[
                if (data.matches.isEmpty) const GroupEmpty('확정된 파트너 매칭이 없습니다.'),
                for (final match in data.matches) ...[
                  GroupRecruitmentCard(
                    post: match.post,
                    note:
                        '매칭 상대 · ${match.partner}'
                        '${match.daysTogether == 0 ? '' : ' · 함께 활동한 날 ${match.daysTogether}일'}',
                    onOpen: () => _open(match.post.id),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _rematch(match),
                      icon: const Icon(Icons.replay),
                      label: const Text('다시 매칭'),
                    ),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _PartnerPreferences extends StatefulWidget {
  const _PartnerPreferences({required this.api, required this.initial});
  final GroupPartnerApi api;
  final PartnerPreference initial;

  @override
  State<_PartnerPreferences> createState() => _PartnerPreferencesState();
}

class _PartnerPreferencesState extends State<_PartnerPreferences> {
  late final _location = TextEditingController(text: widget.initial.location);
  late String _format = widget.initial.format;
  late String _period = widget.initial.period;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final data = await widget.api.save(
        PartnerPreference(_location.text.trim(), _format, _period),
      );
      if (mounted) Navigator.of(context).pop(data);
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('파트너 추천 조건')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _location,
            enabled: !_saving,
            maxLength: 120,
            decoration: const InputDecoration(labelText: '장소 키워드 (선택)'),
          ),
          DropdownButtonFormField<String>(
            initialValue: _format,
            decoration: const InputDecoration(labelText: '경기 방식'),
            items: [
              for (final entry in recruitmentFormats.entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.key.isEmpty ? '무관' : entry.value),
                ),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() => _format = value!),
          ),
          DropdownButtonFormField<String>(
            initialValue: _period,
            decoration: const InputDecoration(labelText: '시간대'),
            items: [
              for (final entry in clubPeriods.entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.key.isEmpty ? '무관' : entry.value),
                ),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() => _period = value!),
          ),
          const SizedBox(height: 12),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('저장'),
          ),
        ],
      ),
    ),
  );
}
