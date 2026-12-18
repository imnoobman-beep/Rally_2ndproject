import 'package:image_picker/image_picker.dart';

class AnalysisModel {
  // 영상 고유번호
  final String videoId;

  // 영상 제목
  final String title;

  // 원본 영상
  final XFile? video;

  // 분석 상태
  String status;

  // 분석 진행률
  int progress;

  // 신규 영상 여부
  bool isNew;
  // 현재 분석 단계
  String stage;
  // 등록 시간
  final DateTime createdAt;

  AnalysisModel({
    required this.videoId,
    required this.title,
    this.video,
    required this.status,
    this.progress = 0,
    this.stage = '분석 대기 중',
    this.isNew = true,
    required this.createdAt,
    });
    // 서버 JSON 데이터를 AnalysisModel 객체로 변환
factory AnalysisModel.fromJson(
  Map<String, dynamic> json,
) {

  final String status = json['status'] ?? 'PENDING';

  // 등록 시간 변환
  final createdAt = json['createdAt'];

  return AnalysisModel(
    videoId: json['videoId'],
    title: json['title'] ?? '제목 없음',
    status: status,

    // 기존 기록은 신규 표시 제외
    isNew: false,

    // 완료 영상은 진행률 100%
    progress: status == 'COMPLETED' ? 100 : 0,

    // 분석 단계 표시
    stage: switch (status) {
      'COMPLETED' => '분석 완료',
      'FAILED' => '분석 실패',
      'PROCESSING' => '분석 진행 중',
      _ => '분석 대기 중',
    },

    // 날짜 데이터 변환
    createdAt: createdAt is int
        ? DateTime.fromMillisecondsSinceEpoch(createdAt)
        : DateTime.parse(createdAt.toString()).toLocal(),
  );
}
}