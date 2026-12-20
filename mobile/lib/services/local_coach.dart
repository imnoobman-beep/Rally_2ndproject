import 'package:flutter/services.dart';

import 'movement_coach.dart';

class LocalCoach {
  static const channel = MethodChannel('rally/coach');
  static Future<String> status() async =>
      await channel.invokeMethod<String>('status') ?? 'unsupported';

  static String prompt(MovementCoach m) {
    final r = m.report;
    if (!r.eligible) throw StateError('insufficient data');
    final drill = m.pairReliable && m.closePercent >= 25
        ? '파트너와 좌우로 서기, 가운데 공을 맡을 사람이 먼저 소리로 알리기, 다른 사람은 빈 쪽으로 이동'
        : r.doubles && m.returns >= 3
        ? '앞쪽에서 중앙으로 돌아오기, 파트너 위치를 보고 빈 쪽으로 이동하기'
        : r.doubles && m.switches >= 2
        ? '파트너와 나란히 서서 시작, 한 명은 네트 앞으로 이동, 다른 한 명은 뒤를 맡기, 역할 교대'
        : r.share(0) >= .5
        ? '네트 앞에서 뒤로 한 걸음 물러나기, 양발로 균형을 잡고 다시 앞으로 출발'
        : r.share(2) >= .5
        ? '코트 뒤에서 출발해 앞으로 이동, 라켓을 들고 네트 앞에서 멈추기'
        : r.doubles
        ? '파트너와 좌우로 서서 같은 방향으로 옆걸음, 두 사람 사이 간격 유지'
        : m.returns >= 3
        ? '앞쪽 모서리를 번갈아 찍은 뒤 중앙으로 복귀, 다음 출발 전 준비 자세'
        : '중앙에서 좌우로 번갈아 이동, 발을 교차하지 않고 중앙으로 돌아오기';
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
    if (text.length < 12 ||
        text.length > 240 ||
        RegExp(r'[0-9a-zA-Z<>\u4e00-\u9fff]|관찰:|목표:|승률|득점|패배|부상|통증|진단')
            .hasMatch(text)) {
      return false;
    }
    return RegExp('[가-힣]').allMatches(text).length >= 10 &&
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
    return (output ?? '').trim().replaceAll(
      RegExp(r'^[12][.)] +', multiLine: true),
      '',
    );
  }
}
