import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/recruitment_api.dart';

class RecruitmentForm extends StatefulWidget {
  const RecruitmentForm({super.key, required this.api, this.clubId});

  final RecruitmentApi api;
  final int? clubId;

  @override
  State<RecruitmentForm> createState() => _RecruitmentFormState();
}

class _RecruitmentFormState extends State<RecruitmentForm> {
  final _key = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _capacity = TextEditingController(text: '1');
  final _description = TextEditingController();
  RecruitmentType _type = RecruitmentType.partner;
  DateTime? _startsAt;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _capacity.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final initial = _startsAt ?? now.add(const Duration(hours: 1));
    final today = DateUtils.dateOnly(now);
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today,
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _startsAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (_saving || !_key.currentState!.validate()) return;
    final startsAt = _startsAt;
    if (startsAt == null || !startsAt.isAfter(DateTime.now())) {
      setState(() => _error = '미래의 모임 일시를 선택해 주세요.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await widget.api.create(
        title: _title.text.trim(),
        type: _type,
        startsAt: startsAt,
        location: _location.text.trim(),
        capacity: int.parse(_capacity.text.trim()),
        description: _description.text.trim(),
        clubId: widget.clubId,
      );
      if (mounted) Navigator.of(context).pop(created);
    } on GroupRequestException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final startsAt = _startsAt;
    final locale = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('모집 글 작성')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _key,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  TextFormField(
                    controller: _title,
                    enabled: !_saving,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: '제목'),
                    validator: (value) => _required(value, '제목을 입력해 주세요.'),
                  ),
                  DropdownButtonFormField<RecruitmentType>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: '모집 유형'),
                    items: [
                      for (final type in RecruitmentType.values)
                        DropdownMenuItem(value: type, child: Text(type.label)),
                    ],
                    onChanged: _saving
                        ? null
                        : (type) => setState(() => _type = type!),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _pickDateTime,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(
                      startsAt == null
                          ? '모임 일시 선택'
                          : '${locale.formatCompactDate(startsAt)} · '
                                '${locale.formatTimeOfDay(TimeOfDay.fromDateTime(startsAt))}',
                    ),
                  ),
                  TextFormField(
                    controller: _location,
                    enabled: !_saving,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: '장소'),
                    validator: (value) => _required(value, '장소를 입력해 주세요.'),
                  ),
                  TextFormField(
                    controller: _capacity,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '모집 인원'),
                    validator: (value) {
                      final capacity = int.tryParse(value?.trim() ?? '');
                      if (capacity == null || capacity < 1 || capacity > 999) {
                        return '1명부터 999명까지 입력해 주세요.';
                      }
                      return null;
                    },
                  ),
                  TextFormField(
                    controller: _description,
                    enabled: !_saving,
                    maxLength: 1000,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(labelText: '설명 (선택)'),
                  ),
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? '등록 중…' : '모집 글 등록'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _required(String? value, String message) =>
      (value?.trim().isEmpty ?? true) ? message : null;
}
