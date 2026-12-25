import 'court_screen.dart';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import '../theme.dart';

class LocalDetection extends StatelessWidget {
  const LocalDetection({
    super.key,
    required this.path,
    required this.controller,
  });
  final String path;
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Text('카메라에 가까운 쪽에서 경기해 주세요. 단식은 1명, 복식은 2명만 추적해요.'),
      FilledButton.icon(
        onPressed: () async {
          await controller.pause();
          if (!context.mounted) return;
          final value = controller.value;
          Navigator.push(
            context,
            rallyNightRoute<void>(
              (_) => CourtScreen(
                path: path,
                ms: value.position.inMilliseconds,
                duration: value.duration.inMilliseconds,
              ),
            ),
          );
        },
        icon: const Icon(Icons.timeline),
        label: const Text('가까운 쪽 선수 분석'),
      ),
    ],
  );
}
