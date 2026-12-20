import 'movement_coach.dart';

/// Local keyword index. Statistics stay outside the generative model.
class Drill {
  final String keys, guide;
  final bool pair;
  const Drill(this.keys, this.guide, {this.pair = false});
  static const spacing = Drill(
    '거리 간격 근접 겹치 파트너 가운데 충돌',
    '파트너와 좌우로 서서 가운데 공을 맡을 사람이 먼저 소리로 알려요. 다른 사람은 빈 쪽을 지켜요.',
    pair: true,
  );
  static const rotate = Drill(
    '로테이션 전환 자리 교대 앞뒤 복식',
    '한 명이 네트 앞으로 들어가면 다른 한 명은 뒤 공간을 맡아요. 신호를 주고 역할을 바꿔 보세요.',
    pair: true,
  );
  static const defence = Drill(
    '수비 대형 포메이션 좌우 공격',
    '우리 팀이 높게 올렸다면 나란히 서서 좌우를 나눠 수비해요. 가운데 공은 미리 담당을 정해요.',
    pair: true,
  );
  static const soloSpacing = Drill(
    '간격 혼자',
    '좌우 수비 위치 중 한쪽에 서서 반대쪽에 표식을 놓아요. 표식 쪽으로 옆걸음하며 가운데를 덮은 뒤 원래 자리로 돌아와요. 실제 간격은 다음 복식 연습에서 확인해요.',
  );
  bool get individual => this == solo || this == soloSpacing;
  static const solo = Drill(
    '혼자 쉐도우 섀도우 그림자 개인',
    '혼자 중앙에서 출발해 앞쪽 표식을 향해 라켓을 내밀고 중앙으로 돌아와요. 다음엔 몸을 옆으로 돌려 뒤쪽 표식까지 이동한 뒤 다시 중앙으로 복귀해요.',
  );
  static const recovery = Drill(
    '중앙 복귀 돌아오 회복 준비',
    '중앙에서 앞쪽 모서리로 움직이고 앞발로 바닥을 밀어 중앙으로 돌아와요. 양발로 균형을 잡고 반대 방향으로 출발해요.',
  );
  static const front = Drill(
    '전위 네트 앞쪽 헤어핀',
    '네트 앞에서는 라켓을 들고 짧게 내밀어요. 앞발로 바닥을 밀어 물러난 뒤 다음 공을 준비해요.',
  );
  static const back = Drill(
    '후위 뒤쪽 후방 뒤로',
    '중앙에서 몸을 옆으로 돌려 뒤쪽으로 이동해요. 균형을 잡은 뒤 다시 앞으로 나와 준비 자세를 취해요.',
  );
  static const foot = Drill(
    '발 스텝 풋워크 사이드',
    '중앙에서 무릎을 살짝 구부리고 좌우로 옆걸음을 연습해요. 발을 교차하지 말고 중앙에서 균형을 다시 잡아요.',
  );
  static const serve = Drill(
    '서비스 서브',
    '서비스 코트에서 대각선으로 짧게 서브해요. 라켓을 바로 들어 리턴을 준비해요.',
  );
  static const all = [
    spacing,
    rotate,
    defence,
    solo,
    recovery,
    front,
    back,
    foot,
    serve,
  ];

  static Drill focus(MovementCoach m) {
    final r = m.report;
    if (!r.eligible) return foot;
    if (m.pairReliable && m.closePercent >= 25) return spacing;
    if (r.doubles && m.switches >= 2) return rotate;
    if (m.returns >= 3) return recovery;
    if (r.share(0) >= .5) return front;
    if (r.share(2) >= .5) return back;
    return r.doubles ? defence : foot;
  }

  static Drill search(MovementCoach m, String q, String history) {
    if (q.contains('혼자')) {
      final topic =
          RegExp('그걸|그거|그럼|이걸|어떻게').hasMatch(q) &&
              !RegExp('앞뒤|전환|네트|후위').hasMatch(q)
          ? '$q ${history.split("\n").first}'
          : q;
      return RegExp('간격|가운데 공|좌우 수비').hasMatch(topic) ? soloSpacing : solo;
    }
    var best = focus(m);
    var high = 0;
    for (final d in all) {
      if (d.pair && !m.report.doubles && !q.contains('복식')) continue;
      final keys = d.keys.split(' ');
      final score =
          keys.where(q.contains).length * 10 +
          keys.where(history.contains).length;
      if (score > high) {
        high = score;
        best = d;
      }
    }
    return best;
  }

  String evidence(MovementCoach m) {
    final r = m.report;
    if (!r.eligible) return '추적 기록이 부족해 일반 연습만 안내해요.';
    if (this == spacing) {
      return m.pairReliable
          ? '함께 감지된 구간의 평균 간격은 ${m.spacing!.toStringAsFixed(2)}m예요. 상황에 따라 적절한 거리는 달라져요.'
          : '함께 추적된 기록이 부족해 실제 간격은 판단하기 어려워요.';
    }
    if (this == rotate) {
      return '전후위 전환이 ${m.switches}회 관찰됐어요. 전환 때 뒤 공간을 누가 맡았는지 확인해 보세요.';
    }
    if (this == recovery) {
      return m.returns == 0
          ? '측정 조건을 충족한 중앙 복귀가 없어서 복귀 속도를 판단하기 어려워요.'
          : '중앙 복귀 ${m.returns}회의 소요 시간 중앙값은 ${m.medianSeconds!.toStringAsFixed(2)}초예요.';
    }
    if (this == serve) return '위치만으로 서브 성공 여부를 확인할 수 없어요.';
    return '전위 ${(100 * r.share(0)).round()}%, 중위 ${(100 * r.share(1)).round()}%, 후위 ${(100 * r.share(2)).round()}%였어요. 위치 비율만으로 약점을 단정하기 어려워요.';
  }
}
