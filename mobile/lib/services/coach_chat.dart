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
    if (RegExp('어떻게|방법|연습|훈련|개선|추천|왜|요령').hasMatch(q)) return null;
    if (RegExp('기록요약|통계|몇미터|얼마나움직|얼마나뛰|퍼센트|비율|이동거리|평균간격|복귀시간|알려줘.*거리')
        .hasMatch(q)) {
      if (RegExp('파트너|간격').hasMatch(q) && !coach.pairReliable) {
        return '두 선수를 함께 추적한 기록이 충분하지 않아 간격을 계산할 수 없어요.';
      }
      return stats;
    }
    return null;
  }

  String clean(String s, int max) => String.fromCharCodes(
    s.replaceAll(RegExp(r'[<>\r\n]'), ' ').runes.take(max),
  );
  String prompt(String q, {bool short = false}) {
    final history = StringBuffer();
    if (!short) {
      for (final turn in turns.reversed.take(2).toList().reversed) {
        history.write(
          '<|im_start|>user\n${clean(turn.question, 38)}<|im_end|>\n<|im_start|>assistant\n${clean(turn.answer, 65)}<|im_end|>\n',
        );
      }
    }
    return '<|im_start|>system\n당신은 배드민턴 코치입니다. 마지막 질문에 한국어 존댓말로만 답하세요. 연습을 물으면 시작 위치와 발을 움직이는 순서를 두 문장으로 설명하세요. 점수나 타격, 실수를 추측하지 마세요. 기록에 없는 수치를 만들지 마세요.\n${coach.report.doubles ? "복식" : "단식"} 기록: $stats<|im_end|>\n'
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
    if (!RegExp('[가-힣]').hasMatch(text) ||
        RegExp(r'<\||<think|[\u4e00-\u9fff]|�').hasMatch(text)) {
      throw const FormatException();
    }
    return text.replaceAll('**', '');
  }
}
