import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../services/analysis_api.dart';

class AnalysisTab extends StatefulWidget {
  final Color forest;
  final Color lime;
  final Color sand;

  const AnalysisTab({
    super.key,
    required this.forest,
    required this.lime,
    required this.sand,
  });

  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab> {
  // main.dart에서 전달받은 색상
  Color get forest => widget.forest;
  Color get lime => widget.lime;
  Color get sand => widget.sand;

  // ① 영상 관련 변수 및 함수
  final ImagePicker picker = ImagePicker();

  XFile? selectedVideo;

  bool isUploading = false;
  Future<void> pickVideo() async {
    //갤러리에서 영상 선택
    final XFile? video = await picker.pickVideo(source: ImageSource.gallery);
    //선택취소시 종료
    if (video == null || !mounted) return;
    //선택한 영상 저장
    setState(() {
      selectedVideo = video;
    });
    debugPrint('영상 이름: ${video.name}');
    debugPrint('영상 경로: ${video.path}');
  }

  // 영상 업로드 및 분석 시작
  Future<void> startAnalysis() async {
    final video = selectedVideo;

    // 영상 미선택 및 중복 요청 방지
    if (video == null || isUploading) return;

    setState(() {
      isUploading = true;
    });

    try {
      // Spring 서버에 영상 전송
      final result = await AnalysisApi.uploadVideo(video);

      debugPrint('영상 ID: ${result['videoId']}');
      debugPrint('분석 상태: ${result['status']}');

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상 업로드 완료! 분석을 시작합니다.')));
    } catch (e) {
      debugPrint('오류 발생: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상 업로드에 실패했습니다.')));
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
        });
      }
    }
  }

  // ② 영상 업로드 화면
  Widget heroIntro() => Card(
    color: sand,
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.video_library_outlined, size: 46, color: forest),
          const SizedBox(height: 12),
          const Text(
            '경기 영상 분석',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          // 영상 선택 전
          if (selectedVideo == null)
            FilledButton.icon(
              onPressed: pickVideo,
              icon: const Icon(Icons.video_call_outlined),
              label: const Text('영상 선택'),
            )
          // 영상 선택 후
          else ...[
            // 선택한 영상 이름
            Text(
              selectedVideo!.name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            // 분석 시작 버튼
            FilledButton.icon(
              onPressed: isUploading ? null : startAnalysis,
              style: FilledButton.styleFrom(
                backgroundColor: lime,
                foregroundColor: forest,
              ),
              icon: isUploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded),

              label: Text(
                isUploading ? '업로드 중...' : '분석 시작',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),

            // 영상 다시 선택
            TextButton(
              onPressed: isUploading ? null : pickVideo,
              child: const Text('다시 선택'),
            ),
          ],
        ],
      ),
    ),
  );

  // ③ 전체 화면 구성
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heroIntro(),

        const SizedBox(height: 24),

        Text(
          '최근 분석',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: forest,
          ),
        ),

        const SizedBox(height: 12),
      ],
    );
  }
}
