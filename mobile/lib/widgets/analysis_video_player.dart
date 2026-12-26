import '../theme/app_text.dart';

import 'local_detection.dart';

import 'package:flutter/foundation.dart';

import '../services/local_video.dart'
    if (dart.library.js_interop) '../services/local_video_web.dart';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:image_picker/image_picker.dart';

class AnalysisVideoPlayer extends StatefulWidget {
  final XFile video;
  final bool localDetection;
  final Color forest;
  final Color lime;

  const AnalysisVideoPlayer({
    super.key,
    required this.video,
    this.localDetection = false,
    required this.forest,
    required this.lime,
  });

  @override
  State<AnalysisVideoPlayer> createState() => _AnalysisVideoPlayerState();
}

class _AnalysisVideoPlayerState extends State<AnalysisVideoPlayer> {
  // 영상 재생 컨트롤러
  late final VideoPlayerController controller;

  // 영상 초기화 상태
  bool isInitialized = false;

  // 영상 오류 여부
  bool hasError = false;

  // 아래에 함수 추가
  // 위젯 생성 시 실행
  @override
  void initState() {
    super.initState();

    // 원본 영상 불러오기
    controller = openVideo(widget.video.path);

    initializeVideo();
  }

  // 영상 초기화
  Future<void> initializeVideo() async {
    try {
      await controller.initialize();

      if (!mounted) return;

      setState(() {
        isInitialized = true;
      });
    } catch (e) {
      debugPrint('영상 초기화 실패: $e');

      if (!mounted) return;

      setState(() {
        hasError = true;
      });
    }
  }

  // 영상 재생 및 일시정지
  Future<void> togglePlay() async {
    if (!isInitialized) return;

    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      // 영상이 끝났으면 처음부터 재생
      if (controller.value.position >= controller.value.duration) {
        await controller.seekTo(Duration.zero);
      }

      if (!mounted) return;

      await controller.play();
    }
  }

  // 영상 시간 변환
  String formatTime(Duration duration) {
    String twoDigits(int number) {
      return number.toString().padLeft(2, '0');
    }

    final minutes = twoDigits(duration.inMinutes);

    final seconds = twoDigits(duration.inSeconds.remainder(60));

    return '$minutes:$seconds';
  }

  // 영상 컨트롤러 메모리 해제
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 영상 오류 발생
    if (hasError) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('영상을 불러올 수 없습니다.'),
      );
    }

    // 영상 로딩 중
    if (!isInitialized) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,

      builder: (context, value, child) {
        if (value.hasError) {
          return const Text('영상 재생 중 오류가 발생했습니다.');
        }

        return Column(
          children: [
            // 영상 재생 화면
            ClipRRect(
              borderRadius: BorderRadius.circular(14),

              child: GestureDetector(
                onTap: togglePlay,

                child: AspectRatio(
                  aspectRatio: value.aspectRatio,

                  child: Stack(
                    alignment: Alignment.center,

                    children: [
                      // 실제 영상
                      VideoPlayer(controller),

                      // 일시정지 상태의 중앙 재생 버튼
                      if (!value.isPlaying)
                        Container(
                          padding: const EdgeInsets.all(12),

                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),

                          child: Icon(
                            Icons.play_arrow_rounded,
                            color: widget.lime,
                            size: 42,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 8),

            // 영상 컨트롤 영역
            Row(
              children: [
                // 재생 및 일시정지 버튼
                IconButton(
                  onPressed: togglePlay,

                  icon: Icon(
                    value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,

                    color: widget.forest,
                  ),
                ),

                // 영상 진행 바
                Expanded(
                  child: VideoProgressIndicator(
                    controller,

                    allowScrubbing: true,

                    colors: VideoProgressColors(
                      playedColor: widget.forest,
                      bufferedColor: Colors.grey.shade400,
                      backgroundColor: Colors.grey.shade300,
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // 재생 시간
                Text(
                  '${formatTime(value.position)} / '
                  '${formatTime(value.duration)}',

                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.detailSize,
                    fontWeight: AppText.detailWeight,
                    color: widget.forest,
                  ),
                ),
              ],
            ),
            if (widget.localDetection &&
                !kIsWeb &&
                defaultTargetPlatform == TargetPlatform.android)
              LocalDetection(path: widget.video.path, controller: controller),
          ],
        );
      },
    );
  }
}
