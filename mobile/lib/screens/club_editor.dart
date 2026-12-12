import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';

enum ClubEntry { club, notice, event }

class ClubEditor extends StatefulWidget {
  const ClubEditor({super.key, required this.entry, required this.save});

  final ClubEntry entry;
  final Future<void> Function(Map<String, Object?>) save;

  @override
  State<ClubEditor> createState() => _ClubEditorState();
}

class _ClubEditorState extends State<ClubEditor> {
  final _formKey = GlobalKey<FormState>();
  final _values = <String, Object?>{};
  DateTime? _startsAt;
  bool _saving = false;
  String? _error;

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startsAt ?? today,
      firstDate: DateUtils.dateOnly(today),
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startsAt ?? today),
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
    if (_saving || !_formKey.currentState!.validate()) return;
    if (widget.entry == ClubEntry.event) {
      final startsAt = _startsAt;
      if (startsAt == null || !startsAt.isAfter(DateTime.now())) {
        setState(() => _error = '미래 일시를 선택해 주세요.');
        return;
      }
      _values['startsAt'] = startsAt.toUtc().toIso8601String();
    }
    _formKey.currentState!.save();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_values);
      if (mounted) Navigator.of(context).pop(true);
    } on GroupRequestException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  Widget _field(
    String name,
    String label, {
    int maxLength = 120,
    bool optional = false,
  }) => TextFormField(
    enabled: !_saving,
    decoration: InputDecoration(labelText: label),
    maxLength: maxLength,
    maxLines: maxLength > 120 ? 4 : 1,
    validator: (value) => !optional && (value == null || value.trim().isEmpty)
        ? '$label 항목을 입력해 주세요.'
        : null,
    onSaved: (value) => _values[name] = value?.trim(),
  );

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.entry) {
      ClubEntry.club => '동호회 만들기',
      ClubEntry.notice => '공지 등록',
      ClubEntry.event => '정기 모임 일정 등록',
    };
    final startsAt = _startsAt;
    final locale = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (widget.entry == ClubEntry.club) ...[
                _field('name', '동호회 이름'),
                _field('region', '활동 지역'),
                _field('venue', '주 이용 구장'),
                _field('schedule', '정기 모임 안내'),
                _field(
                  'description',
                  '소개 (선택)',
                  maxLength: 1000,
                  optional: true,
                ),
              ] else
                _field('title', '제목'),
              if (widget.entry == ClubEntry.notice)
                _field('body', '내용', maxLength: 1000),
              if (widget.entry == ClubEntry.event) ...[
                _field('venue', '장소'),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _pickDate,
                  icon: const Icon(Icons.event),
                  label: Text(
                    startsAt == null
                        ? '일시 선택'
                        : '${locale.formatCompactDate(startsAt)} · '
                              '${locale.formatTimeOfDay(TimeOfDay.fromDateTime(startsAt))}',
                  ),
                ),
              ],
              if (_error case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? '저장 중…' : '저장'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
