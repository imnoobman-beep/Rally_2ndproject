import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';
import '../services/practice_training.dart';
import 'glass_popup.dart';

void openPracticeWarmup(BuildContext context) {
  var catalogue = loadPracticeTraining()..ignore();
  Navigator.of(context).push<void>(
    glassPopupRoute(
      context,
      force: true,
      builder: (_) => StatefulBuilder(
        builder: (context, update) => glassPopupPage(
          context,
          appBar: AppBar(title: const Text('준비 운동')),
          body: PracticeTrainingPanel(
            kind: TrainingKind.warmup,
            future: catalogue,
            retry: () =>
                update(() => catalogue = loadPracticeTraining()..ignore()),
          ),
        ),
      ),
    ),
  );
}

void _start(BuildContext context, List<PracticeTraining> routines) {
  final steps = [for (final routine in routines) ...routine.steps];
  if (steps.isEmpty) return;
  Navigator.of(context).push<void>(
    glassPopupRoute(
      context,
      force: true,
      builder: (_) => _PracticeSession(
        title: routines.map((routine) => routine.title).join(' + '),
        steps: steps,
      ),
    ),
  );
}

class TodayPracticeTraining extends StatelessWidget {
  const TodayPracticeTraining({
    super.key,
    required this.future,
    required this.retry,
  });
  final Future<List<PracticeTraining>> future;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<PracticeTraining>>(
    future: future,
    builder: (context, snapshot) {
      final items = dailyPracticeTraining(
        snapshot.data ?? const [],
        DateTime.now(),
      );
      return Card(
        color: RallyDesign.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: RallyDesign.stroke),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '오늘의 추천 루틴',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: RallyDesign.green),
              ),
              const SizedBox(height: 4),
              if (snapshot.connectionState != ConnectionState.done)
                const LinearProgressIndicator()
              else if (snapshot.hasError)
                TextButton(onPressed: retry, child: const Text('추천 목록 다시 불러오기'))
              else if (items.isEmpty)
                const Text('운영자가 게시한 준비 운동과 훈련 루틴이 여기에 표시됩니다.')
              else ...[
                Text(items.map((item) => item.title).join(' + ')),
                Text(
                  [
                    '약 ${items.fold(0, (sum, item) => sum + item.minutes)}분',
                    if (items.any((item) => item.cooldownMinutes > 0))
                      '마무리 ${items.fold(0, (sum, item) => sum + item.cooldownMinutes)}분 별도',
                  ].join(' · '),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => _start(context, items),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('시작하기'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class PracticeTrainingPanel extends StatefulWidget {
  const PracticeTrainingPanel({
    super.key,
    required this.kind,
    required this.future,
    required this.retry,
  });
  final TrainingKind kind;
  final Future<List<PracticeTraining>> future;
  final VoidCallback retry;

  @override
  State<PracticeTrainingPanel> createState() => _PracticeTrainingPanelState();
}

class _PracticeTrainingPanelState extends State<PracticeTrainingPanel> {
  TrainingLevel _level = TrainingLevel.beginner;
  String? _selected;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<PracticeTraining>>(
    future: widget.future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (snapshot.hasError) {
        return TextButton(
          onPressed: widget.retry,
          child: const Text('목록 다시 불러오기'),
        );
      }
      final training = widget.kind == TrainingKind.routine;
      final items = (snapshot.data ?? const <PracticeTraining>[])
          .where(
            (item) =>
                item.kind == widget.kind && (!training || item.level == _level),
          )
          .toList();
      final current =
          items.where((item) => item.id == _selected).firstOrNull ??
          items.firstOrNull;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                if (training) ...[
                  TodayPracticeTraining(
                    future: widget.future,
                    retry: widget.retry,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final level in TrainingLevel.values)
                        ChoiceChip(
                          label: Text(level.label),
                          selected: _level == level,
                          showCheckmark: false,
                          selectedColor: RallyDesign.lime,
                          labelStyle: TextStyle(
                            color: _level == level
                                ? RallyDesign.ink
                                : RallyDesign.text,
                          ),
                          onSelected: (_) => setState(() {
                            _level = level;
                            _selected = null;
                          }),
                        ),
                    ],
                  ),
                ],
                if (current == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('게시된 ${widget.kind.label}이 없습니다.'),
                  )
                else ...[
                  if (!training || items.length > 1)
                    for (final item in items)
                      Card(
                        child: ListTile(
                          selected: item.id == current.id,
                          selectedTileColor: RallyDesign.raised,
                          title: Text(item.title),
                          subtitle: Text('${item.minutes}분'),
                          onTap: () => setState(() => _selected = item.id),
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(
                    '${current.title} · ${current.minutes}분',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final (index, step)
                      in current.steps.where((step) => !step.cooldown).indexed)
                    _stepCard(context, step, '${index + 1}. ${step.title}'),
                  if (current.cooldownMinutes > 0) ...[
                    const SizedBox(height: 8),
                    Text('마무리', style: Theme.of(context).textTheme.titleMedium),
                    for (final step in current.steps.where(
                      (step) => step.cooldown,
                    ))
                      _stepCard(context, step, step.title),
                  ],
                ],
              ],
            ),
          ),
          if (current != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: FilledButton.icon(
                onPressed: () => _start(context, [current]),
                icon: const Icon(Icons.play_arrow),
                label: Text(training ? '루틴 시작' : '준비 운동 시작'),
              ),
            ),
        ],
      );
    },
  );

  Widget _stepCard(BuildContext context, TrainingStep step, String title) =>
      Card(
        child: ListTile(
          title: Text(title),
          subtitle: Text('${step.minutes}분'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showGlassPopupDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(step.title),
              content: Text('권장 시간 ${step.minutes}분'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('닫기'),
                ),
              ],
            ),
          ),
        ),
      );
}

class _PracticeSession extends StatefulWidget {
  const _PracticeSession({required this.title, required this.steps});
  final String title;
  final List<TrainingStep> steps;

  @override
  State<_PracticeSession> createState() => _PracticeSessionState();
}

class _PracticeSessionState extends State<_PracticeSession> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final last = _index == widget.steps.length - 1;
    return glassPopupPage(
      context,
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          Text('${_index + 1} / ${widget.steps.length} 단계'),
          const SizedBox(height: 8),
          Text(step.title, style: Theme.of(context).textTheme.titleLarge),
          Text('권장 시간 ${step.minutes}분'),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            children: [
              if (_index > 0)
                OutlinedButton(
                  onPressed: () => setState(() => _index--),
                  child: const Text('이전 단계'),
                ),
              FilledButton(
                onPressed: last
                    ? () => Navigator.pop(context)
                    : () => setState(() => _index++),
                child: Text(last ? '완료' : '다음 단계'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
