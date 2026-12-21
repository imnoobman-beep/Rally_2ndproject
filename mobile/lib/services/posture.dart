import 'dart:math' as math;
import 'dart:ui';

class Posture {
  static const caveat = '쉬는 시간도 포함한 영상 전체의 대표 자세예요. 카메라 각도에 따라 다르게 보일 수 있어요.';
  static bool wantsNumbers(String q) =>
      RegExp('몇도|몇배|수치|숫자|통계|각도가얼마|정확한각도').hasMatch(q.replaceAll(' ', ''));
  // Approximate descriptions for display, not biomechanical targets.
  static String describe(int index, double v) {
    if (index == 0) {
      return v < 10
          ? '무릎이 거의 펴져 보여요.'
          : v < 35
          ? '무릎을 살짝 굽힌 모습이에요.'
          : v < 60
          ? '무릎을 굽힌 모습이에요.'
          : '무릎을 깊게 굽힌 모습이에요.';
    }
    if (index == 1) {
      return v < 5
          ? '화면에서 상체가 거의 곧게 서 있어요.'
          : v < 15
          ? '화면에서 상체가 살짝 기울어 보여요.'
          : '화면에서 상체가 눈에 띄게 기울어 보여요.';
    }
    if (v < .9) return '두 발 사이가 어깨너비보다 좁아 보여요.';
    if (v <= 1.1) return '두 발을 어깨너비 정도로 벌린 모습이에요.';
    return v < 1.5
        ? '두 발을 어깨너비보다 조금 넓게 벌린 모습이에요.'
        : '두 발을 어깨너비보다 꽤 넓게 벌린 모습이에요.';
  }

  static const notes =
      '영상 평면의 추정치예요. 무릎은 곧게 편 상태가 0°인 양쪽 굽힘 평균, 상체는 어깨 중심과 골반 중심을 잇는 선이 화면 수직선과 이루는 각도, 스탠스는 양 발목 거리 ÷ 양 어깨 거리예요. 휴식 포함, 항목별 신뢰도 0.6 이상으로 12회 이상이면서 선수 감지 표본의 30% 이상일 때 중앙값을 표시해요. 촬영 각도에 따라 달라져 실제 관절각이나 앞뒤 숙임, 자세의 적합성을 판정할 수 없어요.';
  static const missing = '자세 표본이 부족해요. 이전 버전 기록은 원본 영상을 다시 분석해 주세요.';
  static List<double?> measure(List row) {
    Offset? joint(int i) {
      final j = 2 + i * 3;
      final p = Offset(row[j], row[j + 1]);
      return p.isFinite && row[j + 2] >= .6 ? p : null;
    }

    final s = joint(0),
        t = joint(1),
        h = joint(2),
        g = joint(3),
        k = joint(4),
        l = joint(5),
        a = joint(6),
        b = joint(7);
    double? knee(Offset? hip, Offset? mid, Offset? foot) {
      if (hip == null || mid == null || foot == null) return null;
      final u = mid - hip, v = foot - mid;
      if (u.distance < 6 || v.distance < 6) return null;
      return math.acos(
            ((u.dx * v.dx + u.dy * v.dy) / (u.distance * v.distance)).clamp(
              -1,
              1,
            ),
          ) *
          180 /
          math.pi;
    }

    final left = knee(h, k, a), right = knee(g, l, b);
    double? tilt, stance;
    if (s != null && t != null) {
      if (h != null && g != null) {
        final axis = (h + g - s - t) / 2;
        if (axis.dy >= 8) {
          tilt = math.atan2(axis.dx.abs(), axis.dy) * 180 / math.pi;
        }
      }
      final width = (s - t).distance;
      if (a != null &&
          b != null &&
          width >= 10 &&
          tilt != null &&
          width >= (h! + g! - s - t).distance * .15) {
        stance = (a - b).distance / width;
      }
    }
    return [
      left != null && right != null ? (left + right) / 2 : null,
      tilt,
      stance,
    ];
  }

  static Map<String, String> summarize(
    Iterable<Map<int, List<double?>>> frames,
    int id,
    int count, {
    Map<String, String>? descriptions,
  }) {
    final result = <String, String>{};
    const names = ['양 무릎 굽힘', '상체 기울기', '스탠스 폭'];
    for (int i = 0; i < 3; i++) {
      final xs = frames.map((f) => f[id]?[i]).whereType<double>().toList()
        ..sort();
      final n = xs.length;
      if (n < 12 || n < count * .3) continue;
      final m = (xs[(n - 1) ~/ 2] + xs[n ~/ 2]) / 2;
      final value = i == 2
          ? '${m.toStringAsFixed(2)}배'
          : '${m.toStringAsFixed(1)}°';
      descriptions?[names[i]] = describe(i, m);
      result[names[i]] = '$value (유효 $n/$count)';
    }
    return result;
  }
}
