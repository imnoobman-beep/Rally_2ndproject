import 'motion_details.dart';
import 'posture.dart';

import 'dart:ui';

import 'court_tracking.dart';
import 'player_report.dart';

/// Estimates from on-court positions, independent of shots or possession.
class MovementCoach {
  final PlayerReport report;
  String? flightSummary;
  final postureSummary = <String, String>{};
  late final Map<String, String> posture;
  late final MotionDetails details;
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
    final flight = t.shuttle;
    if (flight.sampled && flight.courtFiltered) {
      final starts = flight.points
          .where((p) => p.start)
          .take(3)
          .map((p) => '${(p.ms / 1000).toStringAsFixed(2)}초');
      flightSummary = starts.isEmpty
          ? '이어지는 궤적을 확인할 수 없음'
          : '선택 코트와 연결된 셔틀콕 추정 궤적 시작 시점 예시 ${starts.join(', ')}';
    }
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
    posture = report.eligible
        ? Posture.summarize(
            t.poses.values,
            report.id,
            t.frames.where((f) => f.containsKey(report.id)).length,
            descriptions: postureSummary,
          )
        : {};
    details = MotionDetails(t, report, pairReliable: pairReliable);
  }

  static String explain(String observation, String meaning, String drill) =>
      '관찰한 모습\n$observation\n\n의미\n$meaning\n\n구체적인 연습 방법\n$drill';

  String get summary {
    if (!report.eligible) return report.advice;
    if (pairReliable && closePercent >= 25) {
      return explain(
        '두 선수가 함께 보일 때 파트너와 가까워진 모습이 눈에 띄었어요.',
        '가까워지는 순간에는 가운데로 오는 공을 누가 맡을지 미리 정해 두면 좋아요. 실제로 서로 방해했는지는 영상에서 확인해 보세요.',
        '파트너와 좌우로 나란히 서세요. 한 사람이 “내가”라고 외치며 가운데로 한 걸음 들어가면 다른 사람은 빈 쪽을 지켜요. 제자리로 돌아와 역할을 바꿔 보세요.',
      );
    }
    if (!report.doubles && returns >= 3) {
      return explain(
        '코트 가운데에서 바깥쪽으로 나갔다가 다시 가운데로 돌아오는 움직임이 반복됐어요.',
        '가운데로 돌아올 때 균형을 잡으면 다음 방향으로 출발하기 쉬워요.',
        '중앙에서 오른쪽 앞 모서리로 이동한 뒤 중앙으로 돌아오세요. 두 발로 균형을 잡고 이번에는 왼쪽 앞 모서리로 출발하세요.',
      );
    }
    if (switches >= 2) {
      return explain(
        '네트 쪽과 코트 뒤쪽을 여러 번 오갔어요.',
        '앞뒤로 방향을 바꿀 때는 멈추고 다시 출발하는 동작이 중요해요.',
        '중앙에서 앞 서비스선까지 갔다가 중앙으로 돌아오세요. 몸을 옆으로 돌려 뒤쪽으로 두 걸음 이동한 뒤 다시 중앙에서 균형을 잡으세요.',
      );
    }
    final zones = ['네트 쪽', '코트 중간', '코트 뒤쪽'];
    final order = [0, 1, 2]
      ..sort((a, b) => report.share(b).compareTo(report.share(a)));
    final first = order.first;
    final focus = report.share(first) - report.share(order[1]) > .1;
    return explain(
      focus ? '${zones[first]}에서 가장 오래 머물렀어요.' : '가장 오래 머문 두 구역의 체류 시간이 비슷했어요.',
      '머문 시간에는 쉬는 시간도 포함돼요. 다른 구역으로 움직일 때 어떻게 출발하는지 살펴보세요.',
      '코트 중간에서 앞 서비스선으로 갔다가 출발점으로 돌아오세요. 이번에는 몸을 옆으로 돌려 뒤쪽으로 이동한 뒤 다시 출발점으로 돌아오세요.',
    );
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
