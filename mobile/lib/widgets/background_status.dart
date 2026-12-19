import 'package:material_ui/material_ui.dart';

import '../services/background_analysis.dart';

class BackgroundStatus extends StatelessWidget {
  const BackgroundStatus({super.key});
  @override
  Widget build(BuildContext context) {
    final job = BackgroundAnalysis.shared;
    return ListenableBuilder(
      listenable: job,
      builder: (context, _) {
        if (!job.running) {
          return job.message == null
              ? const SizedBox.shrink()
              : Text(job.message!);
        }
        return Column(
          children: [
            LinearProgressIndicator(value: job.progress),
            Text(
              job.saving
                  ? '기기에 저장 중…'
                  : '백그라운드 분석 ${(job.progress * 100).floor()}%',
            ),
            Text(
              job.notifications
                  ? '다른 앱을 사용해도 돼요. 완료되면 이 기기에 자동 저장해요.'
                  : '알림이 꺼져 있어요. 영상분석 탭에서 진행 상황을 확인하세요.',
            ),
            TextButton(
              onPressed: job.saving || job.cancelled ? null : job.cancel,
              child: const Text('분석 중단'),
            ),
          ],
        );
      },
    );
  }
}
