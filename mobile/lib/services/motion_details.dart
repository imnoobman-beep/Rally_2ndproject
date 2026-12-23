import 'dart:math' as math;
import 'dart:ui';

import 'court_tracking.dart';
import 'player_report.dart';

/// Only aggregate strings are exposed to the UI and to the coaching request.
class MotionDetails {
  final metrics = <String, String>{};
  double? peakSpeed;
  double? activityConsistency;
  int? visitedCells;

  static const dt = stepMs / 1000;
  static const notes =
      '코트 기준 좌우, 휴식 포함. 연속 위치가 없으면 구간을 끊고 0.25초에 10cm 미만 이동은 정지로 봐요. '
      '최고 속도는 0.5초 평균의 최댓값이에요. 연속한 두 0.5초 구간에서 속도가 2m/s 이상 늘면 급가속, 2m/s 이상 줄어 0.5m/s 이하가 되면 급정지로 추정해요. '
      '좌우는 가로 이동 거리 비율, 대각선은 가로·세로 변위 중 작은 값이 큰 값의 절반 이상인 이동의 거리 비율이에요. '
      '초반·후반은 영상의 처음과 마지막 ⅓이에요. 각 구간에서 5초 이상이고 80% 이상 연속 감지된 경우만 비교해요. '
      '코트를 가로 세 칸, 세로 세 칸으로 나눠 누적 0.5초 이상 머문 칸을 방문으로 세요. 복식 동선 겹침은 같은 시점에 같은 칸에 있던 시간이에요. 충돌이나 실책을 뜻하지 않아요.';
  static String fixed(double x) => x.toStringAsFixed(2);
  static String pct(num a, num b) => '${(100 * a / b).round()}%';

  MotionDetails(CourtTracker t, PlayerReport r, {required bool pairReliable}) {
    if (!r.eligible) return;
    final partner = r.id.isOdd ? r.id + 1 : r.id - 1;
    final third = t.frames.length ~/ 3;
    final periods = [_Period(), _Period()];
    final cells = List.filled(9, 0);
    final team = List.filled(9, 0);
    final recent = <double>[];
    double depth(Offset p) => r.far ? 6.7 - p.dy : p.dy - 6.7;
    bool valid(Offset? p) =>
        p != null &&
        p.isFinite &&
        p.dx >= 0 &&
        p.dx <= 6.1 &&
        depth(p) >= 0 &&
        depth(p) <= 6.7;
    int cell(Offset p) =>
        (depth(p) * 3 / 6.7).floor().clamp(0, 2) * 3 +
        (p.dx * 3 / 6.1).floor().clamp(0, 2);
    int overlap = 0, front = 0, back = 0, segments = 0, starts = 0, stops = 0;
    bool starting = false, stopping = false, hasPeak = false, hasChange = false;
    double left = 0, right = 0, diagonal = 0, distance = 0, peak = 0;
    final diagonals = List<double>.filled(4, 0);
    Offset? prev;
    for (final (i, f) in t.frames.indexed) {
      final p = f[r.id], q = f[partner];
      if (t.breaks.contains(i) || !valid(p)) {
        prev = null;
        recent.clear();
        starting = stopping = false;
      }
      if (!valid(p)) continue;
      final a = cell(p!);
      cells[a]++;
      if (pairReliable && valid(q)) {
        final b = cell(q!);
        team[a]++;
        if (a != b) team[b]++;
        if (a == b) overlap++;
        if (a < 3 && b < 3) front++;
        if (a >= 6 && b >= 6) back++;
      }
      final last = prev;
      prev = p;
      if (last == null) continue;
      final v = p - last;
      final d = v.distance < 0.10 ? 0.0 : v.distance;
      segments++;
      distance += d;
      if (i < third) periods.first.add(d);
      if (i > t.frames.length - third) periods.last.add(d);
      if (d > 0) {
        if (v.dx < 0) {
          left -= v.dx;
        } else {
          right += v.dx;
        }
        final x = v.dx.abs(), y = v.dy.abs();
        if (math.min(x, y) * 2 >= math.max(x, y)) {
          diagonal += d;
          diagonals[(depth(p) < depth(last) ? 0 : 2) + (v.dx < 0 ? 0 : 1)] += d;
        }
      }
      recent.add(d);
      if (recent.length > 4) recent.removeAt(0);
      if (recent.length < 2) continue;
      final speed = (recent.last + recent[recent.length - 2]) / (2 * dt);
      hasPeak = true;
      peak = math.max(peak, speed);
      if (recent.length < 4) continue;
      hasChange = true;
      final delta = speed - (recent[0] + recent[1]) / (2 * dt);
      final up = delta >= 2, down = delta <= -2 && speed <= .5;
      if (up && !starting) starts++;
      if (down && !stopping) stops++;
      starting = up;
      stopping = down;
    }
    if (segments == 0) return;
    metrics['평균 속도'] = '${fixed(distance / (segments * dt))} m/s';
    if (hasPeak) {
      peakSpeed = peak;
      metrics['최고 속도'] = '${fixed(peak)} m/s';
    }
    if (hasChange) metrics['급가속 · 급정지 추정'] = '$starts회 · $stops회';
    if (left + right >= 1) {
      final l = (left * 100 / (left + right)).round();
      metrics['왼쪽 · 오른쪽 이동'] = '$l% · ${100 - l}%';
    }
    if (distance >= 1) {
      metrics['대각선 이동'] = pct(diagonal, distance);
      if (diagonal >= 1) {
        const names = ['좌전방', '우전방', '좌후방', '우후방'];
        metrics['대각선 방향별 거리'] = [
          for (final (i, d) in diagonals.indexed)
            '${names[i]} ${d.toStringAsFixed(1)}m',
        ].join(' · ');
      }
    }
    String coverage(List<int> grid) =>
        '${grid.where((n) => n * dt >= .5).length}/9칸';
    String sparse(List<int> grid) {
      const names = [
        '좌전방',
        '중앙 전방',
        '우전방',
        '좌측 중간',
        '중앙',
        '우측 중간',
        '좌후방',
        '중앙 후방',
        '우후방',
      ];
      return [
        for (int i = 0; i < 9; i++)
          if (grid[i] * dt < .5) names[i],
      ].join(' · ');
    }

    if (sparse(cells).isNotEmpty) metrics['방문 0.5초 미만'] = sparse(cells);
    visitedCells = cells.where((n) => n * dt >= .5).length;
    metrics['방문 영역'] = coverage(cells);
    metrics['전위 · 중위 · 후위 방문 칸'] = [
      for (int j = 0; j < 9; j += 3) gridCount(cells, j),
    ].join(' · ');
    if (pairReliable) {
      String seconds(int n) => '${fixed(n * dt)}초';
      metrics['파트너 동선 겹침 추정'] = seconds(overlap);
      metrics['두 선수 동시 전위 · 후위'] = '${seconds(front)} · ${seconds(back)}';
      if (sparse(team).isNotEmpty) metrics['팀 방문 0.5초 미만'] = sparse(team);
      metrics['팀 방문 영역'] = coverage(team);
    }
    if (periods.every(
      (p) => p.count * dt >= 5 && p.count >= (third - 1) * .8,
    )) {
      final early = periods.first.active / periods.first.count;
      final lateActivity = periods.last.active / periods.last.count;
      if (early > 0 || lateActivity > 0) {
        activityConsistency = 100 * (1 - (early - lateActivity).abs());
      }
      final first = periods.first.speed, last = periods.last.speed;
      metrics['초반 → 후반 평균 속도'] = '${fixed(first)} → ${fixed(last)} m/s';
      metrics['초반 → 후반 활동 시간 비율'] = periods
          .map((p) => pct(p.active, p.count))
          .join(' → ');
    }
  }
  static String gridCount(List<int> grid, int start) =>
      '${grid.sublist(start, start + 3).where((n) => n * dt >= .5).length}/3';
}

class _Period {
  int count = 0, active = 0;
  double distance = 0;
  double get speed => distance / (count * MotionDetails.dt);
  void add(double d) {
    count++;
    distance += d;
    if (d > 0) active++;
  }
}
