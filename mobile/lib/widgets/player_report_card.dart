import '../services/motion_details.dart';
import '../services/posture.dart';
import 'coach_panel.dart';
import '../services/movement_coach.dart';

import 'package:material_ui/material_ui.dart';

import '../services/player_report.dart';
import '../services/court_tracking.dart';

class PlayerReportCard extends StatefulWidget {
  final CourtTracker tracker;
  final String scope;
  final VoidCallback? onChat;
  const PlayerReportCard({
    super.key,
    required this.tracker,
    this.scope = '전체 영상',
    this.onChat,
  });
  @override
  State<PlayerReportCard> createState() => _PlayerReportCardState();
}

class _PlayerReportCardState extends State<PlayerReportCard> {
  late final reports = List.generate(
    widget.tracker.playerCount,
    (i) => PlayerReport(widget.tracker, i + 1),
  );
  late final coaches = [
    for (final r in reports) MovementCoach(widget.tracker, r),
  ];
  bool choosing = false;
  Future<void> choose(int? id) async {
    final t = widget.tracker;
    if (choosing) return;
    setState(() => choosing = true);
    try {
      await t.choosePlayer(id);
      if (mounted && id != null) setState(() => selected = id - 1);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('본인 정보를 저장하지 못했어요. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => choosing = false);
    }
  }

  Widget picker(CourtTracker t) {
    final me = t.myPlayer;
    if (t.perSide == 1) {
      return me == null ? const SizedBox.shrink() : Text('P$me · 나 (단식 자동 지정)');
    }
    final ids = [
      for (final r in reports)
        if (!r.far && r.observed > 0) r.id,
    ];
    if (ids.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          me == null ? '어느 선수가 본인인가요?' : '내 선수 · P$me',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          t.persistPlayer == null
              ? '본인을 지정한 뒤 영상 기록을 저장해 주세요.'
              : me == null
              ? '코트 지도에서 번호를 확인하고 선택하면 마이페이지에 기록이 쌓여요.'
              : '마이페이지의 내 영상 기록에 저장했어요.',
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final id in ids)
              OutlinedButton.icon(
                icon: Icon(
                  me == id ? Icons.check_circle : Icons.person_outline,
                ),
                label: Text(me == id ? 'P$id · 지정됨' : 'P$id 나로 지정'),
                onPressed: choosing || me == id ? null : () => choose(id),
              ),
            if (me != null)
              TextButton(
                onPressed: choosing ? null : () => choose(null),
                child: const Text('본인 지정 해제'),
              ),
          ],
        ),
        const Divider(height: 24),
      ],
    );
  }

  late int selected = widget.tracker.myPlayer != null
      ? widget.tracker.myPlayer! - 1
      : reports.indexWhere((r) => r.observed > 0).clamp(0, reports.length - 1);
  @override
  Widget build(BuildContext context) {
    final r = reports[selected];
    final coach = coaches[selected];
    final style = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            picker(widget.tracker),
            Text('선수별 분석', style: style.titleLarge),
            Wrap(
              spacing: 8,
              children: [
                for (final item in reports)
                  ChoiceChip(
                    label: Text(
                      'P${item.id}${item.id == widget.tracker.myPlayer ? ' · 나' : ''}',
                    ),
                    selected: item == r,
                    onSelected: (_) => setState(() => selected = item.id - 1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${r.far ? "먼 쪽" : "가까운 쪽"} 코트 · 유효 위치 ${r.observed} / ${r.total}개',
            ),
            if (r.observed == 0)
              const Text('이 선수의 코트 안 위치가 기록되지 않았어요.')
            else ...[
              if (widget.tracker.overheadSwing.counts[r.id]
                  case final count?) ...[
                Text('스매시형 스윙 후보 · ${count}회'),
                const Text('관절 움직임에서 찾은 실험 지표예요. 클리어와 헛스윙도 포함될 수 있어요.'),
              ],
              Text(
                r.segments == 0
                    ? '연속 감지 기록이 없어 거리를 계산할 수 없어요.'
                    : '추정 이동거리  ${r.meters.toStringAsFixed(1)} m',
                style: style.titleMedium,
              ),
              const Text('코트 안에서 연속으로 감지한 구간만 합산했어요.'),
              const SizedBox(height: 16),
              Text('위치 히트맵', style: style.titleMedium),
              const Center(child: Text('네트')),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: AspectRatio(
                    aspectRatio: 6.1 / 6.7,
                    child: CustomPaint(painter: _HeatPainter(r)),
                  ),
                ),
              ),
              const Center(child: Text('베이스라인')),
              const Text('좌우는 영상 기준이에요. 밝은 노란색일수록 자주 머문 곳이에요.'),
              const SizedBox(height: 12),
              for (int i = 0; i < 3; i++)
                Row(
                  children: [
                    Text(PlayerReport.zones[i]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: r.share(i),
                        minHeight: 8,
                      ),
                    ),
                    SizedBox(
                      width: 54,
                      child: Text(
                        '${(100 * r.share(i)).round()}%',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              const Divider(height: 28),
              Text('움직임 분석', style: style.titleMedium),
              ExpansionTile(
                title: const Text('전후 이동과 복식 간격 수치'),
                children: [
                  Text('전위 ↔ 후위 전환  ${coach.switches}회'),
                  Text(
                    coach.returns == 0
                        ? '중앙 복귀  ·  완료된 왕복 없음'
                        : '중앙 복귀 중앙값  ${coach.medianSeconds!.toStringAsFixed(2)}초 · ${coach.returns}회',
                  ),
                  if (r.doubles) ...[
                    if (coach.pairReliable) ...[
                      Text('파트너 평균 간격  ${coach.spacing!.toStringAsFixed(2)} m'),
                      Text(
                        '1.5m 미만 근접 비율  ${coach.closePercent}% · 동시 감지 ${(coach.paired * stepMs / 1000).toStringAsFixed(1)}초',
                      ),
                    ] else
                      const Text('두 선수의 연속 위치를 충분히 확인할 수 없어 간격 분석을 보류했어요.'),
                  ],
                ],
              ),
              ExpansionTile(
                title: const Text('선수 자세 분석'),
                children: [
                  if (coach.posture.isEmpty)
                    const Text(Posture.missing)
                  else ...[
                    for (final line in coach.postureSummary.values)
                      ListTile(title: Text(line)),
                    Text(Posture.caveat, style: style.bodySmall),
                    ExpansionTile(
                      title: const Text('측정값과 계산 기준 보기'),
                      children: [
                        for (final e in coach.posture.entries)
                          ListTile(title: Text(e.key), subtitle: Text(e.value)),
                        Text(Posture.notes, style: style.bodySmall),
                      ],
                    ),
                  ],
                ],
              ),
              if (coach.details.metrics.isNotEmpty)
                ExpansionTile(
                  key: ValueKey(r.id),
                  tilePadding: EdgeInsets.zero,
                  title: const Text('이동 상세 분석'),
                  subtitle: const Text('속도와 이동 방향, 코트에서 다녀온 구역의 측정값 보기'),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in coach.details.metrics.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 12,
                          runSpacing: 3,
                          children: [
                            Text(item.key),
                            Text(item.value, style: style.titleSmall),
                          ],
                        ),
                      ),
                    if (!coach.details.metrics.containsKey('초반 → 후반 평균 속도'))
                      const Text('처음과 마지막 구간의 감지 시간이 충분할 때 활동량을 비교해요.'),
                    const SizedBox(height: 8),
                    Text(MotionDetails.notes, style: style.bodySmall),
                  ],
                ),
              ExpansionTile(
                title: const Text('계산 기준'),
                children: [
                  const Text(
                    '각 선수의 코트 절반을 앞·중간·뒤로 나눠요. 전위와 후위에서 각각 두 시점 이상 연속으로 확인된 이동을 전환으로 세요. 중앙 1m 안에서 출발해 2m 밖에 도달한 뒤 다시 1m 안으로 돌아올 때까지의 시간을 재요. 감지가 끊기면 이어 세지 않아요.',
                  ),
                  if (r.doubles)
                    const Text(
                      '간격은 두 사람이 함께 감지된 시점 기준이에요. 1.5m 미만은 가까이 있었음을 뜻해요. 수비 범위가 겹쳤는지, 어떤 전술이 적절했는지는 영상에서 확인해 주세요.',
                    ),
                ],
              ),
              Text(
                r.eligible ? 'AI 추적 기반 연습 제안' : '코칭 보류',
                style: style.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(coach.summary),
              CoachPanel(
                scope: widget.scope,
                session: widget.tracker,
                onChat: widget.onChat,
                key: ObjectKey(coach),
                coach: coach,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeatPainter extends CustomPainter {
  final PlayerReport report;
  _HeatPainter(this.report);
  @override
  void paint(Canvas canvas, Size size) {
    final peak = report.bins.reduce((a, b) => a > b ? a : b);
    final w = size.width / PlayerReport.cols,
        h = size.height / PlayerReport.rows;
    final paint = Paint();
    for (int i = 0; i < report.bins.length; i++) {
      final f = peak == 0 ? 0.0 : report.bins[i] / peak;
      paint.color = Color.lerp(
        const Color(0xff123e2c),
        const Color(0xffffec54),
        f,
      )!;
      canvas.drawRect(
        Rect.fromLTWH(
          i % PlayerReport.cols * w,
          (i ~/ PlayerReport.cols) * h,
          w,
          h,
        ),
        paint,
      );
    }
    final line = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.5;
    for (final y in [1.98, 5.94]) {
      final dy = size.height * y / 6.7;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), line);
    }
    for (final x in [0.46, 5.64]) {
      final dx = size.width * x / 6.1;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), line);
    }
    canvas.drawLine(
      Offset(size.width / 2, size.height * 1.98 / 6.7),
      Offset(size.width / 2, size.height),
      line,
    );
  }

  @override
  bool shouldRepaint(_HeatPainter old) => report != old.report;
}
