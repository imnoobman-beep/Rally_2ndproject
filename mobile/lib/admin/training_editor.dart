import 'package:material_ui/material_ui.dart';

import '../services/practice_training.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

class TrainingEditor extends StatefulWidget {
  const TrainingEditor({
    super.key,
    required this.repository,
    required this.kind,
    this.item,
  });
  final AdminRepository repository;
  final AdminKind kind;
  final AdminRecord? item;

  @override
  State<TrainingEditor> createState() => _TrainingEditorState();
}

class _TrainingEditorState extends State<TrainingEditor> {
  final _form = GlobalKey<FormState>();
  late final _kind = widget.kind == AdminKind.tactic
      ? TrainingKind.warmup
      : TrainingKind.routine;
  late final _existing = PracticeTraining.parse(
    id: widget.item?.id ?? '',
    title: widget.item?.title ?? '',
    kind: _kind,
    body: widget.item?.detail ?? '',
  );
  late final _title = TextEditingController(text: widget.item?.title);
  late final _steps = TextEditingController(text: _lines(false));
  late final _cooldown = TextEditingController(text: _lines(true));
  late TrainingLevel _level = _existing?.level ?? TrainingLevel.beginner;
  late String _status = widget.item?.status ?? 'DRAFT';
  bool _saving = false;
  String? _error;

  String _lines(bool cooldown) => [
    for (final step in _existing?.steps ?? const <TrainingStep>[])
      if (step.cooldown == cooldown) '${step.title} | ${step.minutes}',
  ].join('\n');

  @override
  void dispose() {
    _title.dispose();
    _steps.dispose();
    _cooldown.dispose();
    super.dispose();
  }

  List<TrainingStep>? _parse(String? input, {required bool cooldown}) {
    final rows = (input ?? '')
        .split('\n')
        .map((row) => row.trim())
        .where((row) => row.isNotEmpty);
    final steps = <TrainingStep>[];
    for (final row in rows) {
      final parts = row.split('|');
      if (parts.length != 2) return null;
      final title = parts.first.trim();
      final minutes = int.tryParse(parts.last.trim());
      if (title.isEmpty ||
          title.length > 80 ||
          minutes == null ||
          minutes < 1 ||
          minutes > 180) {
        return null;
      }
      steps.add((title: title, minutes: minutes, cooldown: cooldown));
      if (steps.length > 12) return null;
    }
    return steps;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final training = PracticeTraining(
      id: widget.item?.id ?? '',
      title: _title.text.trim(),
      kind: _kind,
      level: _level,
      steps: [
        ..._parse(_steps.text, cooldown: false)!,
        if (_kind == TrainingKind.routine)
          ..._parse(_cooldown.text, cooldown: true)!,
      ],
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final item = widget.item;
      if (item == null) {
        await widget.repository.create(
          widget.kind,
          training.title,
          training.encode(),
        );
      } else {
        await widget.repository.save(
          item.copyWith(
            title: training.title,
            detail: training.encode(),
            status: _status,
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.toString();
        });
      }
    }
  }

  Widget _stepField(
    TextEditingController controller, {
    required bool cooldown,
  }) => TextFormField(
    controller: controller,
    enabled: !_saving,
    maxLines: 4,
    decoration: InputDecoration(
      labelText: cooldown ? '마무리 운동 (선택)' : '운동 순서',
      helperText: '한 줄에 운동 이름 | 시간(분)',
      hintText: cooldown ? '정리 스트레칭 | 5' : '그립과 서비스 | 5',
    ),
    validator: (value) {
      final steps = _parse(value, cooldown: cooldown);
      return steps == null || (!cooldown && steps.isEmpty)
          ? '운동 이름과 1~180분을 입력해 주세요. 최대 12개까지 가능합니다.'
          : null;
    },
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${_kind.label} ${widget.item == null ? '등록' : '수정'}'),
    scrollable: true,
    content: SizedBox(
      width: 460,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _title,
              enabled: !_saving,
              maxLength: 100,
              decoration: const InputDecoration(labelText: '목록 제목'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? '제목을 입력해 주세요.' : null,
            ),
            if (_kind == TrainingKind.routine) ...[
              DropdownButtonFormField<TrainingLevel>(
                initialValue: _level,
                decoration: const InputDecoration(labelText: '난이도'),
                items: [
                  for (final level in TrainingLevel.values)
                    DropdownMenuItem(value: level, child: Text(level.label)),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _level = value!),
              ),
              const SizedBox(height: 12),
            ],
            _stepField(_steps, cooldown: false),
            if (_kind == TrainingKind.routine) ...[
              const SizedBox(height: 12),
              _stepField(_cooldown, cooldown: true),
            ],
            const SizedBox(height: 12),
            if (widget.item == null)
              const Text('등록 후 목록에서 다시 열어 상태를 게시로 바꾸면 사용자에게 표시됩니다.')
            else
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: '공개 상태'),
                items: [
                  for (final status in {...widget.kind.statuses, _status})
                    DropdownMenuItem(
                      value: status,
                      child: Text(statusLabel(status)),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _status = value!),
              ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? '저장 중…' : '저장'),
      ),
    ],
  );
}
