import 'growth_radar.dart';

import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../services/match_growth.dart';
import '../services/gemini_coach.dart';
import 'gemini_consent.dart';

class GrowthPanel extends StatefulWidget {
  final LazyBox<String> box;
  final Map<String, int> rows;
  const GrowthPanel({super.key, required this.box, required this.rows});
  @override
  State<GrowthPanel> createState() => _GrowthPanelState();
}

class _GrowthPanelState extends State<GrowthPanel> {
  late final data = MatchGrowth.load(widget.box, widget.rows);
  bool? doubles;
  int index = 0;
  String metric = '공격 시도 횟수';
  String? reply;
  bool sending = false;

  Future<void> ask(MatchGrowth current, MatchGrowth previous) async {
    if (coachBusy.value || sending) return;
    coachBusy.value = true;
    setState(() => sending = true);
    try {
      if (await confirmGemini(context, growth: true) != true || !mounted) {
        return;
      }
      final answer = await GeminiCoach.growth(current, previous);
      if (mounted) setState(() => reply = answer);
    } on CoachFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      coachBusy.value = false;
      if (mounted) setState(() => sending = false);
    }
  }

  Widget trend(List<MatchGrowth> games) {
    final recent = games.take(10).toList();
    final max = recent.fold<double>(
      0,
      (v, g) => (g.metrics[metric] ?? 0) > v ? g.metrics[metric]! : v,
    );
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButton<String>(
          value: metric,
          isExpanded: true,
          items: [
            for (final m in [
              '공격 시도 횟수',
              '활동 일관성',
              '최고 이동 속도',
              '코트 사용 범위',
              '중앙 복귀',
              if (games.first.doubles) '파트너 간격',
            ])
              DropdownMenuItem(
                value: m,
                child: Text('$m 추이 · ${MatchGrowth.unit(m)}'),
              ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => metric = v);
          },
        ),
        Text(
          '최근 영상 ${recent.length}개 · 오른쪽이 최신',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, g) in recent.indexed.toList().reversed)
                InkWell(
                  onTap: sending
                      ? null
                      : () => setState(() {
                          index = i;
                          reply = null;
                        }),
                  child: SizedBox(
                    width: 62,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          g.display(metric).split(' ').first,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 22,
                          height:
                              3.0 +
                              (max == 0
                                  ? 0.0
                                  : 64 * (g.metrics[metric] ?? 0) / max),
                          decoration: BoxDecoration(
                            color: g.metrics[metric] == null
                                ? c.outlineVariant
                                : i == index
                                ? c.primary
                                : c.primaryContainer,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        Text(
                          g.date.substring(5, 10),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        Text(
                          '#${games.length - i}',
                          style: TextStyle(
                            fontWeight: i == index
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<MatchGrowth>>(
    future: data,
    builder: (context, s) {
      if (s.hasError) return const Text('성장 분석을 불러오지 못했어요.');
      if (!s.hasData) return const LinearProgressIndicator();
      final all = s.data!;
      final omitted = widget.rows.length - all.length;
      final mode = doubles ?? (all.isNotEmpty && all.first.doubles);
      final games = all.where((g) => g.doubles == mode).toList();
      final now = games.isEmpty ? null : games[index];
      final prev = now?.comparable == true
          ? games.skip(index + 1).where((game) => game.comparable).firstOrNull
          : null;
      final theme = Theme.of(context).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('영상별 성장 분석', style: theme.titleLarge),
          Text(
            '영상 한 편 전체를 한 기록으로 보고, 같은 단식·복식 구분에서 직전에 저장한 유효 영상과 비교해요.',
            style: theme.bodySmall,
          ),
          if (omitted > 0)
            Text(
              '추적이 불안정하거나 유효한 기록이 부족한 영상 $omitted개는 비교에서 제외했어요.',
              style: theme.bodySmall,
            ),
          if (all.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final d in [false, true])
                  if (all.any((g) => g.doubles == d))
                    ChoiceChip(
                      label: Text(
                        '${d ? "복식" : "단식"} ${all.where((g) => g.doubles == d).length}개',
                      ),
                      selected: d == mode,
                      onSelected: sending
                          ? null
                          : (_) => setState(() {
                              doubles = d;
                              index = 0;
                              reply = null;
                              metric = '공격 시도 횟수';
                            }),
                    ),
              ],
            ),
          if (now == null) ...[
            GrowthRadar(
              current: null,
              previous: null,
              history: const [],
              selected: metric,
              onSelect: (name) => setState(() => metric = name),
            ),
            const Text('영상을 분석하고 본인 기록을 저장하면 여기에 수치가 표시돼요.'),
          ],
          if (now != null) ...[
            if (games.length > 1) trend(games),
            DropdownButton<int>(
              isExpanded: true,
              value: index,
              items: [
                for (final (i, g) in games.indexed)
                  DropdownMenuItem(
                    value: i,
                    child: Text(
                      '#${games.length - i} · ${g.date.substring(5)} · ${g.duration} · ${g.name} · P${g.player}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: sending
                  ? null
                  : (i) {
                      if (i != null) {
                        setState(() {
                          index = i;
                          reply = null;
                        });
                      }
                    },
            ),
            GrowthRadar(
              current: now,
              previous: prev,
              history: games,
              selected: metric,
              onSelect: (name) => setState(() => metric = name),
            ),
            if (now.attackAttempts case final attempts?
                when attempts.isNotEmpty)
              ExpansionTile(
                title: Text('공격 시도 후보 ${attempts.length}회'),
                children: [
                  for (final a in attempts)
                    ListTile(
                      title: Text(
                        '${(a.ms ~/ 60000).toString().padLeft(2, "0")}:${(a.ms ~/ 1000 % 60).toString().padLeft(2, "0")}.${(a.ms % 1000).toString().padLeft(3, "0")}',
                      ),
                      subtitle: Text(
                        '팔 움직임과 손목 근처 셔틀이 겹쳤고 상대 코트 방향 궤적이 이어졌어요. 손목 거리 몸통 길이 ${a.distance.toStringAsFixed(2)}배 · 화면상 속도 ${a.speed.toStringAsFixed(2)}/초',
                      ),
                    ),
                ],
              ),
            if (!now.comparable)
              const Text('추적 자료가 부족해 레이더 지표를 계산하지 못했어요.')
            else if (prev == null)
              Text(
                games.length == 1
                    ? '같은 단식 또는 복식 영상을 하나 더 저장하면 변화를 비교할 수 있어요.'
                    : '첫 번째 기록이에요. 이후 영상을 선택하면 이전 영상과 비교할 수 있어요.',
              )
            else ...[
              Text(
                '이전 영상 · ${prev.date} · ${prev.duration} · P${prev.player}',
                style: theme.bodySmall,
              ),
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    now.compare(prev),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Table(
              columnWidths: const {0: FlexColumnWidth(1.25)},
              children: [
                for (final row in [
                  ['지표', if (prev != null) '이전', '선택 영상'],
                  for (final m in [
                    '공격 시도 횟수',
                    '전위 비중',
                    '중위 비중',
                    '후위 비중',
                    '중앙 복귀',
                    if (mode) '파트너 간격',
                  ])
                    [m, if (prev != null) prev.display(m), now.display(m)],
                ])
                  TableRow(
                    children: [
                      for (final (i, v) in row.indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Text(
                            v,
                            textAlign: i == 0
                                ? TextAlign.left
                                : TextAlign.right,
                            style: i == row.length - 1
                                ? theme.labelLarge
                                : theme.bodySmall,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            for (final p in {...?prev?.posture.keys, ...now.posture.keys})
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '$p · ${prev == null ? "" : "${prev.posture[p] ?? "—"} → "}${now.posture[p] ?? "—"}',
                  style: theme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '연속 감지 시간 기준이며 휴식도 포함돼요. 중앙 복귀는 3회 이상일 때의 중앙값이에요. — 표시는 자료 부족을 뜻해요. 촬영 각도와 경기 상황에 따라 달라질 수 있어요.',
              style: theme.bodySmall,
            ),
            if (prev != null) ...[
              if (reply != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: SelectableText(reply!),
                )
              else
                ValueListenableBuilder<bool>(
                  valueListenable: coachBusy,
                  builder: (_, busy, child) => OutlinedButton.icon(
                    onPressed: busy ? null : () => ask(now, prev),
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(sending ? '비교하는 중…' : 'AI 코치에게 두 영상 비교 받기'),
                  ),
                ),
            ],
          ],
          const Divider(height: 28),
        ],
      );
    },
  );
}
