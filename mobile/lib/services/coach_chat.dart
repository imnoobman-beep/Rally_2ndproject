import 'coach_drills.dart';

import 'package:flutter/services.dart';

import 'local_coach.dart';
import 'movement_coach.dart';

typedef CoachTurn = ({String question, String answer});

class CoachChat {
  final MovementCoach coach;
  final List<CoachTurn> turns = [];
  CoachChat(this.coach);

  String get stats {
    final r = coach.report;
    if (!r.eligible) return '위치 데이터가 부족해 일반 연습만 안내할 수 있어요.';
    return [
      if (r.segments > 0) '이동 거리 ${r.meters.toStringAsFixed(1)}m',
      '전위 ${(r.share(0) * 100).round()}% · 중위 ${(r.share(1) * 100).round()}% · 후위 ${(r.share(2) * 100).round()}%',
      '전후위 전환 ${coach.switches}회',
      if (coach.returns > 0)
        '중앙 복귀 ${coach.returns}회 (중앙값 ${coach.medianSeconds!.toStringAsFixed(2)}초)'
      else
        '완료된 중앙 복귀 없음',
      if (coach.pairReliable)
        '파트너 평균 간격 ${coach.spacing!.toStringAsFixed(2)}m · 근접 ${coach.closePercent}%',
    ].join(' · ');
  }

  String? measured(String question) {
    final q = question.replaceAll(RegExp(r'\s+'), '');
    if (RegExp('몇타|타수|몇점|승률|실점|스매시횟수|누가이|누가쳤').hasMatch(q)) {
      return '선수 위치만 분석해서 타격 횟수나 득점 결과는 알 수 없어요.';
    }
    if (RegExp('어떻게|방법|연습|훈련|개선|추천|왜|요령|유지|해야|해석|적절|괜찮|좋은|문제|조언').hasMatch(q)) {
      return null;
    }
    if (RegExp('기록요약|통계|몇미터|얼마나움직|얼마나뛰|퍼센트|비율|이동거리|평균간격|복귀시간|알려줘.*거리')
        .hasMatch(q)) {
      if (RegExp('파트너|간격').hasMatch(q) && !coach.pairReliable) {
        return '두 선수를 함께 추적한 기록이 충분하지 않아 간격을 계산할 수 없어요.';
      }
      return stats;
    }
    return null;
  }

  Drill drill(String q) => Drill.search(
    coach,
    q,
    turns.reversed.take(2).map((e) => e.question).join('\n'),
  );
  String clean(String s, int max) => String.fromCharCodes(
    s
        .replaceAll(RegExp(r'[0-9]+([.][0-9]+)?[%m초회]?'), '')
        .replaceAll(RegExp(r'[<>\r\n]'), ' ')
        .runes
        .take(max),
  );
  String prompt(String q, {bool short = false}) {
    final history = StringBuffer();
    if (!short && !drill(q).individual && !RegExp('간격|거리|서브').hasMatch(q)) {
      for (final turn in turns.reversed.take(2).toList().reversed) {
        history.write(
          '<|im_start|>user\n${clean(turn.question, 38)}<|im_end|>\n<|im_start|>assistant\n${clean(turn.answer, 65)}<|im_end|>\n',
        );
      }
    }
    return '<|im_start|>system\n한국어 배드민턴 코치입니다. 참고 동작을 바탕으로 마지막 질문에 존댓말 두 문장으로 답하세요. 훈련 동작만 알려주세요. 수치, 실력 평가, 경기 원인 추측은 금지합니다.\n참고 동작: ${drill(q).guide}<|im_end|>\n'
        '$history<|im_start|>user\n${clean(q, 160)} /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n';
  }

  Future<String> generate(String q, {required bool install}) async {
    Future<String?> ask(bool short) => LocalCoach.channel.invokeMethod<String>(
      'generate',
      {'prompt': prompt(q, short: short), 'install': install},
    );
    String? raw;
    try {
      raw = await ask(false);
    } on PlatformException catch (e) {
      if (e.code != 'infer' || turns.isEmpty) rethrow;
      raw = await ask(true);
    }
    final text = (raw ?? '').trim().replaceAll(
      RegExp(r'^[1-9][.)] +', multiLine: true),
      '',
    );
    final d = drill(q);
    final cleaned = text.replaceAll('**', '');
    final safe =
        LocalCoach.accept(cleaned) &&
        !(d.individual &&
            RegExp('파트너|상대|둘이|다른 사람|다른 선수|동료|함께|서로|한 명|두 사람|두 명')
                .hasMatch(cleaned));
    final answer = safe ? cleaned : d.guide;
    final personal = RegExp('내 |기록|개선|약점|분석|간격|왜|문제|부족').hasMatch(q);
    return personal ? '${d.evidence(coach)}\n\n$answer' : answer;
  }
}
