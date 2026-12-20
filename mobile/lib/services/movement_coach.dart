import 'dart:ui';

import 'court_tracking.dart';
import 'player_report.dart';

/// Estimates from on-court positions, independent of shots or possession.
class MovementCoach {
  final PlayerReport report;
  int switches = 0, paired = 0, close = 0;
  double _spacing = 0;
  final _returns = <int>[];
  bool partnerJump = false;
  int get returns => _returns.length;
  double? get medianSeconds {
    if (returns == 0) return null;
    final mid = returns ~/ 2;
    return (_returns[mid] + _returns[(returns - 1) ~/ 2]) * stepMs / 2000;
  }

  double? get spacing => paired == 0 ? null : _spacing / paired;
  int get closePercent => paired == 0 ? 0 : (100 * close / paired).round();
  bool get pairReliable =>
      !partnerJump &&
      report.eligible &&
      paired * stepMs >= 5000 &&
      paired >= report.total * .8;

  MovementCoach(CourtTracker t, this.report) {
    final id = report.id;
    final partner = id.isOdd ? id + 1 : id - 1;
    final center = Offset(3.05, report.far ? 3.35 : 10.05);
    bool valid(Offset? p) =>
        p != null &&
        p.isFinite &&
        p.dx >= 0 &&
        p.dx <= 6.1 &&
        (p.dy - center.dy).abs() <= 3.350001;
    Offset? previous, previousPartner;
    int? departure;
    bool ready = false;
    int extreme = 0, candidate = 0, streak = 0;
    for (final (i, f) in t.frames.indexed) {
      final p = f[id];
      final q = report.doubles ? f[partner] : null;
      final boundary = t.breaks.contains(i);
      if (!boundary &&
          valid(q) &&
          previousPartner != null &&
          (q! - previousPartner).distance > 2.5) {
        partnerJump = true;
      }
      previousPartner = valid(q) ? q : null;
      if (boundary ||
          !valid(p) ||
          (previous != null && (p! - previous).distance > 2.5)) {
        departure = null;
        ready = false;
        extreme = 0;
        streak = 0;
        candidate = 0;
      }
      previous = valid(p) ? p : null;
      if (p == null || previous == null) continue;
      if (valid(q)) {
        final gap = (p - q!).distance;
        _spacing += gap;
        paired++;
        if (gap < 1.5) close++;
      }
      final radius = (p - center).distance;
      if (radius <= 1) {
        if (departure != null) _returns.add(i - departure);
        departure = null;
        ready = true;
      } else if (ready && radius >= 2) {
        departure = i;
        ready = false;
      }
      final depth = report.far ? 6.7 - p.dy : p.dy - 6.7;
      final zone = depth < 6.7 / 3
          ? 1
          : depth >= 6.7 * 2 / 3
          ? 2
          : 0;
      streak = zone == candidate ? streak + 1 : 1;
      candidate = zone;
      if (zone != 0 && streak == 2) {
        if (extreme != 0 && extreme != zone) switches++;
        extreme = zone;
      }
    }
    _returns.sort();
  }

  String get cue {
    if (!report.eligible) return report.advice;
    if (pairReliable && closePercent >= 25) {
      return '두 선수가 함께 잡힌 시간의 $closePercent%에서 간격이 1.5m 미만이었어요. 두 사람이 같은 공을 향해 움직였는지 영상을 확인하고, 가운데 공을 누가 맡을지 미리 정해 보세요.';
    }
    if (!report.doubles && returns >= 3) {
      return '중앙 복귀 $returns회의 중앙값은 ${medianSeconds!.toStringAsFixed(2)}초예요. 코트 네 모서리를 번갈아 다녀오면서 중앙에서 준비 자세를 잡는 시간을 다음 연습과 비교해 보세요.';
    }
    if (switches >= 2) {
      return '전위와 후위를 $switches회 오갔어요. ${report.doubles ? "앞뒤로 자리를 바꿀 때 파트너와 동선이 겹치는 장면을 확인해 보세요." : "앞뒤로 이동한 뒤 균형을 잡고 다음 방향으로 출발하는 연습을 해보세요."}';
    }
    return report.advice;
  }
}
