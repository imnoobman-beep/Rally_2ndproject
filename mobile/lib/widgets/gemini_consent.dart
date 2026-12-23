import 'package:material_ui/material_ui.dart';

final coachBusy = ValueNotifier<bool>(false);
Future<bool?> confirmGemini(BuildContext context, {bool growth = false}) =>
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gemini 코칭을 사용할까요?'),
        content: SingleChildScrollView(
          child: Text(
            growth
                ? '선택한 영상과 직전 비교 영상의 단식·복식 구분, 이동·위치·중앙 복귀·파트너 간격과 자세 요약을 Firebase AI Logic을 통해 Gemini에 보내요. 영상, 사진, 원본 좌표, 선수 번호, 영상 이름과 날짜는 보내지 않아요. 무료 서비스에서는 입력과 답변이 서비스 개선에 사용될 수 있어요.'
                : 'Google Firebase AI Logic을 통해 질문, 최근 두 번의 문답, 선수의 이동·활동량·복식 위치 통계, 자세 요약, 셔틀콕 관련 질문 시 추정 궤적 감지 여부, 연습 자료를 Gemini에 보내요. 영상, 사진, 원본 좌표는 보내지 않아요.\n\n개인정보는 입력하지 마세요. 무료 서비스에서는 입력과 답변이 서비스 개선에 사용될 수 있어요. 이 화면을 나가면 다음에 다시 물어봐요.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('동의하고 전송'),
          ),
        ],
      ),
    );
