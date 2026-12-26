import '../theme/app_text.dart';

import 'analysis_result_screen.dart';
import '../widgets/guest_history.dart';
import '../widgets/background_status.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';

import 'package:image_picker/image_picker.dart';

import '../widgets/analysis_video_player.dart';
import '../models/analysis_model.dart';
import '../services/analysis_api.dart';

class AnalysisTab extends StatefulWidget {
  final bool guest;

  /// 모임에는 서버에서 분석한 영상만 연결할 수 있어 그 화면에서는 서버 분석을 먼저 고릅니다.
  final bool preferServer;
  final Color forest;
  final Color lime;
  final Color sand;

  const AnalysisTab({
    super.key,
    this.guest = false,
    this.preferServer = false,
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

  // Android의 기존 기기 내 분석을 회원도 사용할 수 있도록 한다.
  late bool _preferLocal = !widget.preferServer;
  bool get _supportsLocal =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _useLocal => widget.guest || (_supportsLocal && _preferLocal);

  void _selectAnalysisMode(bool local) {
    if (widget.guest ||
        !_supportsLocal ||
        isUploading ||
        local == _preferLocal) {
      return;
    }
    setState(() => _preferLocal = local);
    if (!local && !isLoading) loadAnalysisList();
  }

  // ① 영상 관련 변수 및 함수
  final ImagePicker picker = ImagePicker();

  XFile? selectedVideo;

  bool isUploading = false;
  int uploadPercent = 0;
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

  // 분석 영상 목록
  final List<AnalysisModel> analysisList = [];
  // 삭제 진행 중인 영상 ID
  final Set<String> deletingIds = {};

  //분석 목록 로딩 여부
  bool isLoading = true;

  //분석 목록 조회 실패 여부
  bool hasLoadError = false;

  // 영상분석 화면 최초 생성 시 실행
  @override
  void initState() {
    super.initState();

    if (_useLocal) {
      isLoading = false;
    } else {
      loadAnalysisList();
    }
  }

  // DB 분석 목록 불러오기
  Future<void> loadAnalysisList() async {
    if (_useLocal) return;
    setState(() {
      isLoading = true;
      hasLoadError = false;
    });

    try {
      // Spring에 분석 목록 요청
      final data = await AnalysisApi.getAnalysisList();

      if (!mounted) return;

      // JSON 데이터를 AnalysisModel 객체로 변환
      final loadedList = data
          .where((item) => item['videoId'] != null)
          .map((item) => AnalysisModel.fromJson(item))
          .toList();

      // 기존 목록에 있는 영상 ID 확인
      final existingIds = analysisList.map((item) => item.videoId).toSet();

      // 중복되지 않는 영상만 추가
      final newItems = loadedList
          .where((item) => existingIds.add(item.videoId))
          .toList();

      setState(() {
        analysisList.addAll(newItems);
      });

      // 진행 중인 분석 상태 조회 재개
      for (final analysis in newItems) {
        if (analysis.status == 'PENDING' || analysis.status == 'PROCESSING') {
          checkAnalysisStatus(analysis);
        }
      }

      debugPrint('분석 목록 조회 성공: ${analysisList.length}개');
    } catch (e) {
      debugPrint('분석 목록 조회 실패: $e');

      if (!mounted) return;

      setState(() {
        hasLoadError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // 영상 업로드 및 분석 시작
  Future<void> startAnalysis() async {
    final video = selectedVideo;

    // 영상 미선택 및 중복 요청 방지
    if (_useLocal || video == null || isUploading) return;

    setState(() {
      isUploading = true;
      uploadPercent = 0;
    });

    try {
      // Spring 서버에 영상 전송
      final timer = Stopwatch()..start();
      final result = await AnalysisApi.uploadVideo(
        video,
        onProgress: (fraction) {
          final percent = (fraction * 100).floor();
          if (!mounted || percent == uploadPercent) return;
          if (percent == 100) {
            debugPrint('전송 완료 ${timer.elapsedMilliseconds}ms');
          }
          setState(() => uploadPercent = percent);
        },
      );
      debugPrint('분석 접수까지 ${timer.elapsedMilliseconds}ms');
      if (!mounted) return;

      // 분석 영상 객체 생성
      final analysis = AnalysisModel(
        videoId: result['videoId'],
        title: video.name,
        video: video,
        status: result['status'],
        createdAt: DateTime.now(),
      );

      // 최근 분석 목록에 추가
      setState(() {
        analysisList.insert(0, analysis);

        // 영상 선택 초기화
        selectedVideo = null;
      });
      //실시간 분석상태 조회 시작
      checkAnalysisStatus(analysis);

      debugPrint('영상 ID: ${result['videoId']}');
      debugPrint('분석 상태: ${result['status']}');

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상 업로드 완료! 분석을 시작합니다.')));
    } catch (e) {
      debugPrint('오류 발생: $e');

      if (!mounted) return;

      final status = RegExp(r'HTTP (\d{3})|\((401|413)\)')
          .firstMatch(e.toString());
      final code = status?.group(1) ?? status?.group(2);
      final message = switch (code) {
        '401' => '로그인 세션이 만료되었습니다. 다시 로그인해 주세요.',
        '413' => '영상 파일이 서버의 업로드 용량 제한을 초과했습니다.',
        null => '영상 업로드에 실패했습니다. 서버 연결을 확인해 주세요.',
        _ => '영상 업로드에 실패했습니다. (HTTP $code)',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
        });
      }
    }
  }

  Future<void> checkAnalysisStatus(AnalysisModel analysis) async {
    // 재시도 횟수
    int retryCount = 0;

    while (mounted && analysisList.contains(analysis)) {
      try {
        // Spring 서버에서 진행률 조회
        final result = await AnalysisApi.getStatus(analysis.videoId);

        // 조회 성공 시 재시도 횟수 초기화
        retryCount = 0;

        if (!mounted || !analysisList.contains(analysis)) return;

        // 분석 정보 갱신
        setState(() {
          analysis.status = result['status'];
          analysis.progress = result['progress'] ?? 0;
          analysis.stage = result['stage'] ?? '분석 중';
        });

        debugPrint('분석 단계: ${analysis.stage}');
        debugPrint('진행률: ${analysis.progress}%');

        // 분석 완료 또는 실패 시 반복 종료
        if (analysis.status == 'COMPLETED' || analysis.status == 'FAILED') {
          break;
        }
      } catch (e) {
        debugPrint('분석 상태 조회 오류: $e');

        retryCount++;

        // 연속 3회 실패 시 조회 중단
        if (retryCount >= 3) {
          if (!mounted || !analysisList.contains(analysis)) return;

          setState(() {
            analysis.stage = '분석 상태 확인 불가';
          });

          break;
        }
      }

      // 3초 후 다시 조회
      await Future.delayed(const Duration(seconds: 3));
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
          const RallyArtwork(asset: RallyDesign.analysis, height: 166),
          const SizedBox(height: 12),
          const Text(
            '경기 영상 분석',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.titleSize,
              fontWeight: AppText.titleWeight,
            ),
          ),
          const SizedBox(height: 16),
          if (!widget.guest && _supportsLocal) ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('휴대폰 분석'),
                  selected: _useLocal,
                  onSelected: isUploading
                      ? null
                      : (_) => _selectAnalysisMode(true),
                ),
                ChoiceChip(
                  label: const Text('서버 분석'),
                  selected: !_useLocal,
                  onSelected: isUploading
                      ? null
                      : (_) => _selectAnalysisMode(false),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          // 영상 선택 전
          if (_useLocal && _supportsLocal)
            const Text(
              '서버에 업로드하지 않고 휴대폰에서 분석해요. 기록은 이 기기의 회원과 게스트가 함께 볼 수 있어요.',
            ),
          if (widget.guest && !_supportsLocal)
            const Text('게스트는 업로드 없이 이 기기에서 영상을 재생할 수 있어요.'),
          if (!_useLocal && _supportsLocal)
            const Text('영상을 서버에 업로드하고 AI 서버로 분석해요. 결과는 계정에 저장돼요.'),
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
              style: const TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.detailSize,
                fontWeight: AppText.detailWeight,
              ),
            ),

            const SizedBox(height: 16),

            if (_useLocal)
              AnalysisVideoPlayer(
                key: ObjectKey(selectedVideo),
                localDetection: true,
                video: selectedVideo!,
                forest: forest,
                lime: lime,
              )
            else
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
                  isUploading
                      ? (uploadPercent == 100
                            ? '서버 응답 대기 중'
                            : '업로드 중 $uploadPercent%')
                      : '분석 시작',
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                  ),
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
  // 영상 삭제 처리
  Future<void> deleteAnalysis(AnalysisModel analysis) async {
    // 중복 삭제 방지
    if (deletingIds.contains(analysis.videoId)) return;

    // 삭제 확인 팝업
    final confirm = await showDialog<bool>(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: sand,

          title: Text(
            '분석 기록 삭제',
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.titleSize,
              fontWeight: AppText.titleWeight,
              color: RallyDesign.green,
            ),
          ),

          content: Text(
            '${analysis.title}\n\n'
            '원본 영상과 모든 분석 결과가 삭제됩니다.\n'
            '삭제 후에는 복구할 수 없습니다.',
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('취소'),
            ),

            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },

              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),

              child: const Text('삭제'),
            ),
          ],
        );
      },
    );

    // 삭제 취소
    if (confirm != true || !mounted) return;

    setState(() {
      deletingIds.add(analysis.videoId);
    });

    try {
      // Spring 삭제 API 요청
      await AnalysisApi.deleteAnalysis(analysis.videoId);

      if (!mounted) return;

      // 서버 삭제 성공 후 목록 제거
      setState(() {
        analysisList.remove(analysis);
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상과 분석 기록이 삭제되었습니다.')));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          deletingIds.remove(analysis.videoId);
        });
      }
    }
  }

  // 분석 영상 카드
  Widget analysisCard(AnalysisModel analysis) {
    return Card(
      key: ValueKey(analysis.videoId),
      color: sand,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),

      child: ExpansionTile(
        // 영상 아이콘
        leading: Icon(Icons.ondemand_video_rounded, color: RallyDesign.green),

        // 영상 제목
        title: Row(
          children: [
            Expanded(
              child: Text(
                analysis.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                ),
              ),
            ),

            // NEW 배지
            if (analysis.isNew)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: lime,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'NEW',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.detailSize,
                    fontWeight: AppText.detailWeight,
                    color: RallyDesign.green,
                  ),
                ),
              ),
          ],
        ),

        // 분석 상태
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),

            // 분석 단계와 퍼센트
            Row(
              children: [
                Expanded(
                  child: Text(
                    analysis.stage,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.detailSize,
                      fontWeight: AppText.detailWeight,
                      color: RallyDesign.green,
                    ),
                  ),
                ),

                Text(
                  '${analysis.progress}%',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.subtitleSize,
                    fontWeight: AppText.subtitleWeight,
                    color: RallyDesign.green,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // 진행률 표시
            ClipRRect(
              borderRadius: BorderRadius.circular(10),

              child: LinearProgressIndicator(
                value: analysis.progress / 100,
                minHeight: 7,
                backgroundColor: RallyDesign.stroke,
                color: analysis.status == 'FAILED' ? Colors.red : lime,
              ),
            ),

            const SizedBox(height: 8),
          ],
        ),

        // 카드 펼침 여부
        onExpansionChanged: (expanded) {
          if (expanded && analysis.isNew) {
            setState(() {
              analysis.isNew = false;
            });
          }
        },

        // 펼쳤을 때 표시할 내용

        // 펼쳤을 때 원본 영상 표시
        children: [
          if (analysis.video != null)
            Padding(
              padding: const EdgeInsets.all(16),

              child: AnalysisVideoPlayer(
                video: analysis.video!,
                forest: forest,
                lime: lime,
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('서버 영상 재생 기능 준비 중'),
            ),
          if (analysis.status == 'COMPLETED')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton.icon(
                icon: const Icon(Icons.insights),
                label: const Text('분석 결과 보기'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AnalysisResultScreen(
                      videoId: analysis.videoId,
                      title: analysis.title,
                      forest: forest,
                      lime: lime,
                      sand: sand,
                    ),
                  ),
                ),
              ),
            ),
          // 분석 기록 삭제 버튼
          Align(
            alignment: Alignment.centerRight,

            child: Padding(
              padding: const EdgeInsets.only(right: 12, bottom: 8),

              child: TextButton.icon(
                onPressed: deletingIds.contains(analysis.videoId)
                    ? null
                    : () => deleteAnalysis(analysis),

                icon: const Icon(Icons.delete_outline, size: 20),

                label: Text(
                  deletingIds.contains(analysis.videoId) ? '삭제 중...' : '삭제',
                ),

                style: TextButton.styleFrom(foregroundColor: Colors.red),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 분석 상태 한글 변환
  String statusText(String status) {
    switch (status) {
      case 'PENDING':
        return '분석 대기 중';

      case 'PROCESSING':
        return '분석 진행 중';

      case 'COMPLETED':
        return '분석 완료';

      case 'FAILED':
        return '분석 실패';

      default:
        return '상태 확인 중';
    }
  }

  // ③ 전체 화면 구성
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 영상 업로드 화면
        heroIntro(),

        const SizedBox(height: 24),

        Text(
          _useLocal ? '이 기기의 분석 기록' : '최근 분석',
          style: TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.subtitleSize,
            fontWeight: AppText.subtitleWeight,
            color: RallyDesign.green,
          ),
        ),

        const SizedBox(height: 12),

        // 분석 목록 로딩 중
        if (_useLocal) ...[
          const BackgroundStatus(),
          const GuestHistory(),
        ] else if (isLoading)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: CircularProgressIndicator(color: RallyDesign.green),
            ),
          )
        // 분석 목록 조회 실패
        else if (hasLoadError)
          Column(
            children: [
              const Text('분석 기록을 불러오지 못했습니다.'),

              TextButton(
                onPressed: loadAnalysisList,
                child: const Text('다시 시도'),
              ),
            ],
          )
        // 분석 목록이 비어 있을 경우
        else if (analysisList.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                '아직 분석한 영상이 없습니다.',
                style: TextStyle(color: RallyDesign.muted),
              ),
            ),
          )
        // 분석 목록 출력
        else
          ...analysisList.map((analysis) => analysisCard(analysis)),
      ],
    );
  }
}
