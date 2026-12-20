import 'coach_drills.dart';

import 'package:flutter/services.dart';

import 'movement_coach.dart';

class LocalCoach {
  static const channel = MethodChannel('rally/coach');
  static Future<String> status() async =>
      await channel.invokeMethod<String>('status') ?? 'unsupported';

  static String prompt(MovementCoach m) {
    final r = m.report;
    if (!r.eligible) throw StateError('insufficient data');
    final drill = Drill.focus(m).guide;
    return '''<|im_start|>system
당신은 배드민턴 코치입니다. 주어진 동작을 쉽게 설명하세요. 짧은 한국어 두 문장만 작성하세요.<|im_end|>
<|im_start|>user
단식 훈련: 코트 모서리로 이동, 중앙 복귀<|im_end|>
<|im_start|>assistant
네 모서리 중 한 곳을 골라 빠르게 이동하세요. 중앙으로 돌아와 무릎을 살짝 구부리고 다음 방향을 준비하세요.<|im_end|>
<|im_start|>user
${r.doubles ? '복식' : '단식'} 훈련: $drill<|im_end|>
<|im_start|>assistant
<think>

</think>

''';
  }

  static bool accept(String text) {
    if (text.length < 8 ||
        RegExp(r'약점|부족|잘못|원인|기록|비율|평균|필수|반드시|무조건|실수|정확히|미터|퍼센트|�|(.{5,})\1')
            .hasMatch(text) ||
        text.length > 240 ||
        RegExp(r'[0-9a-zA-Z<>\u4e00-\u9fff]|관찰:|목표:|승률|득점|패배|부상|통증|진단')
            .hasMatch(text)) {
      return false;
    }
    return RegExp('[가-힣]').allMatches(text).length >= 6 &&
        RegExp(r'[다요죠][.!]?$').hasMatch(text);
  }

  static Future<String> generate(
    MovementCoach m, {
    required bool install,
  }) async {
    final output = await channel.invokeMethod<String>('generate', {
      'prompt': prompt(m),
      'install': install,
    });
    final text = (output ?? '').trim().replaceAll(
      RegExp(r'^[12][.)] +', multiLine: true),
      '',
    );
    return accept(text) ? text : Drill.focus(m).guide;
  }
}
