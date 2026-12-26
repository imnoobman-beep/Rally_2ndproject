import '../theme/app_text.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/match_growth.dart';

class GrowthRadar extends StatelessWidget {
  final MatchGrowth? current;
  final MatchGrowth? previous;
  final List<MatchGrowth> history;
  final String selected;
  final ValueChanged<String> onSelect;
  final List<String>? _serverNames;
  final Map<String, double>? _serverMetrics;
  final Map<String, double> _serverLimits;
  const GrowthRadar({
    super.key,
    required this.current,
    required this.previous,
    required this.history,
    required this.selected,
    required this.onSelect,
  }) : _serverNames = null,
       _serverMetrics = null,
       _serverLimits = const {};

  const GrowthRadar.server({
    super.key,
    required List<String> names,
    required Map<String, double>? metrics,
    required Map<String, double> limits,
    required this.selected,
    required this.onSelect,
  }) : _serverNames = names,
       _serverMetrics = metrics,
       _serverLimits = limits,
       current = null,
       previous = null,
       history = const [];

  static List<String> axes() => [
    '공격 시도 횟수',
    '활동 일관성',
    '최고 이동 속도',
    '코트 사용 범위',
    '중앙 복귀',
  ];

  static double? fraction(double? value, double limit) {
    if (value == null || !value.isFinite) return null;
    return limit > 0 ? (value / limit).clamp(0.0, 1.0) : 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final names = _serverNames ?? axes();
    final server = _serverNames != null;
    String display(String name) {
      if (!server) return current?.display(name) ?? '—';
      final value = _serverMetrics?[name];
      if (value == null) return '—';
      if (name == '코트 사용 범위') return '${value.toInt()}/9칸';
      if (name == '공격 시도 횟수') return '${value.toInt()}회';
      return '${value.toStringAsFixed(1)} ${MatchGrowth.unit(name)}';
    }

    final limits = [
      for (final name in names)
        if (name == '활동 일관성')
          100.0
        else if (name == '코트 사용 범위')
          9.0
        else if (server)
          _serverLimits[name] ?? 0.0
        else
          history
              .where((g) => g.doubles == (current?.doubles ?? false))
              .fold<double>(0, (m, g) => math.max(m, g.metrics[name] ?? 0.0)),
    ];
    List<double?> values(MatchGrowth g) => [
      for (final (i, name) in names.indexed)
        fraction(g.metrics[name], limits[i]),
    ];
    final match = current;
    final now = server
        ? [
            for (final (i, name) in names.indexed)
              fraction(_serverMetrics?[name], limits[i]),
          ]
        : match == null
        ? List<double?>.filled(names.length, null)
        : values(match);
    final old = previous == null ? null : values(previous!);
    final focus = names.indexOf(selected);
    final colors = Theme.of(context).colorScheme;
    final currentColor = colors.primary;
    final previousColor = colors.tertiary;
    final small = AppText.detail.copyWith(
      color: colors.onSurfaceVariant,
      height: 1.45,
    );
    final bright = AppText.item.copyWith(color: colors.onSurface);
    final note = server
        ? '웹 서버 분석에서 계산된 지표만 표시해요.'
        : switch (selected) {
            '중앙 복귀' => '바깥일수록 중앙에 돌아오는 데 더 오래 걸렸어요.',
            '공격 시도 횟수' => '관절과 셔틀 궤적이 함께 잡힌 공격 후보 수예요. 영상 길이에 영향을 받아요.',
            '활동 일관성' => '100%에 가까울수록 처음과 마지막 ⅓의 활동 시간 비율이 비슷해요.',
            '최고 이동 속도' => '가장 빠르게 움직인 0.5초 구간의 평균 속도예요.',
            _ => '내 코트를 9칸으로 나눠 누적 0.5초 이상 머문 칸을 세어요.',
          };
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('움직임 비교', style: bright),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              if (current != null || _serverMetrics != null)
                Text(
                  '●  선택 영상',
                  style: AppText.detail.copyWith(color: currentColor),
                ),
              if (previous != null)
                Text(
                  '◇  이전 영상',
                  style: AppText.detail.copyWith(color: previousColor),
                ),
            ],
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (_, box) {
                    final w = box.maxWidth;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _RadarPainter(
                              now,
                              old,
                              focus,
                              currentColor,
                              previousColor,
                              colors.outlineVariant,
                            ),
                          ),
                        ),
                        for (final (i, name) in names.indexed)
                          Align(
                            alignment: Alignment(
                              _axis(i, names.length).dx,
                              _axis(i, names.length).dy,
                            ),
                            child: SizedBox(
                              width: w * .255,
                              height: w * .18,
                              child: Semantics(
                                button: true,
                                selected: i == focus,
                                label: '$name 선택 영상 ${display(name)}',
                                child: InkWell(
                                  onTap: () => onSelect(name),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            name,
                                            style: TextStyle(
                                              fontFamily: AppText.family,
                                              fontSize: AppText.detailSize,
                                              fontWeight: AppText.detailWeight,
                                              color: i == focus
                                                  ? currentColor
                                                  : colors.onSurface,
                                            ),
                                          ),
                                          Text(display(name), style: small),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          const Divider(),
          const SizedBox(height: 6),
          Text(selected, style: bright),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 3,
            children: [
              if (previous != null)
                Text(
                  '이전  ${previous!.display(selected)}',
                  style: small.copyWith(color: previousColor),
                ),
              Text(
                '선택  ${display(selected)}',
                style: small.copyWith(color: currentColor),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(note, style: small),
          const SizedBox(height: 6),
          if (server)
            Text('서버 결과에 없는 지표는 —로 표시해요.', style: small)
          else
            Text(
              '축 이름을 눌러 비교하세요. 활동 일관성은 100%, 코트 사용 범위는 9칸이 바깥선이에요. 다른 축은 같은 경기 유형의 기록 최댓값을 기준으로 표시해요. 자료가 부족하면 점을 표시하지 않아요.',
              style: small,
            ),
        ],
      ),
    );
  }
}

Offset _axis(int i, int n) =>
    Offset.fromDirection(-math.pi / 2 + 2 * math.pi * i / n);

class _RadarPainter extends CustomPainter {
  final List<double?> now;
  final List<double?>? old;
  final int focus;
  final Color currentColor;
  final Color previousColor;
  final Color gridColor;

  _RadarPainter(
    this.now,
    this.old,
    this.focus,
    this.currentColor,
    this.previousColor,
    this.gridColor,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final n = now.length;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * (n == 5 ? .259 : .267);
    Offset point(int i, double v) => center + _axis(i, n) * (radius * v);
    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..color = gridColor;
    for (int k = 1; k <= 4; k++) {
      canvas.drawPath(
        Path()..addPolygon([for (int i = 0; i < n; i++) point(i, k / 4)], true),
        grid,
      );
    }
    for (int i = 0; i < n; i++) {
      canvas.drawLine(
        center,
        point(i, 1),
        i == focus
            ? (Paint()
                ..color = currentColor.withAlpha(150)
                ..strokeWidth = 2)
            : grid,
      );
    }
    void series(List<double?> values, Color color, bool dashed) {
      final pen = Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      if (!values.contains(null)) {
        canvas.drawPath(
          Path()..addPolygon([
            for (int i = 0; i < n; i++) point(i, values[i]!),
          ], true),
          Paint()..color = color.withAlpha(dashed ? 16 : 45),
        );
      }
      for (int i = 0; i < n; i++) {
        final j = (i + 1) % n;
        if (values[i] == null) continue;
        final a = point(i, values[i]!);
        if (values[j] != null) {
          final b = point(j, values[j]!);
          if (dashed) {
            final len = (b - a).distance;
            for (double d = 0; d < len; d += 8) {
              canvas.drawLine(
                Offset.lerp(a, b, d / len)!,
                Offset.lerp(a, b, math.min(1.0, (d + 4) / len))!,
                pen,
              );
            }
          } else {
            canvas.drawLine(a, b, pen);
          }
        }
        if (dashed) {
          canvas.drawPath(
            Path()..addPolygon([
              for (int k = 0; k < 4; k++) a + _axis(k, 4) * 5,
            ], true),
            pen,
          );
        } else {
          canvas.drawCircle(a, 3.5, Paint()..color = color);
        }
      }
    }

    series(now, currentColor, false);
    if (old != null) series(old!, previousColor, true);
  }

  @override
  bool shouldRepaint(_RadarPainter other) =>
      other.now != now ||
      other.old != old ||
      other.focus != focus ||
      other.currentColor != currentColor ||
      other.previousColor != previousColor ||
      other.gridColor != gridColor;
}

class GrowthModeButtons extends StatelessWidget {
  const GrowthModeButtons({super.key, required this.doubles, this.onChanged});

  final bool doubles;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final mode in [false, true])
        ChoiceChip(
          label: Text(mode ? '복식' : '단식'),
          selected: mode == doubles,
          onSelected: onChanged == null ? null : (_) => onChanged!(mode),
        ),
    ],
  );
}
