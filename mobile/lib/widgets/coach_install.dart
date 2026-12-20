import 'package:material_ui/material_ui.dart';

final coachBusy = ValueNotifier<bool>(false);
Future<bool?> confirmCoachInstall(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('AI 코치 모델 받기'),
    content: const Text(
      'Qwen3 1.7B 모델을 Hugging Face에서 한 번 다운로드해요(약 1.83GB). Wi-Fi 연결을 권장해요. 이후에는 오프라인으로 사용할 수 있어요. 영상과 선수 기록은 전송하지 않아요.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx, false),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(ctx, true),
        child: const Text('다운로드'),
      ),
    ],
  ),
);
