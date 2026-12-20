import 'video_upload.dart' if (dart.library.js_interop) 'video_upload_web.dart';

import 'dart:convert';

import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';

import 'api_endpoint.dart';

import 'package:image_picker/image_picker.dart';

class AnalysisApi {
  //Spring 서버 주소
  static String get baseUrl => '$rallyApi/analyses';
  //영상 업로드 및 분석 요청
  static Future<Map<String, dynamic>> uploadVideo(
    XFile video, {
    void Function(double)? onProgress,
  }) async {
    //요청 주소 설정
    final uri = Uri.parse(baseUrl);

    return sendVideo(uri, video, onProgress);
  }

  // 영상 분석 진행 상태 조회
  static Future<Map<String, dynamic>> getStatus(String videoId) async {
    // 요청 주소
    final uri = Uri.parse('$baseUrl/status/$videoId');

    // Spring 서버에 GET 요청
    final response = await sessionClient.get(uri);

    // 요청 성공
    if (response.statusCode == 200) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } else {
      throw Exception('분석 상태 조회 실패: ${response.statusCode}');
    }
  }

  // DB에 저장된 분석 목록 조회
  static Future<List<Map<String, dynamic>>> getAnalysisList() async {
    // 요청 주소
    final uri = Uri.parse(baseUrl);

    // Spring 서버에 목록 요청
    final response = await sessionClient.get(uri);

    // 요청 성공
    if (response.statusCode == 200) {
      // JSON 데이터 변환
      final List<dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));

      // 리스트 반환
      return data.cast<Map<String, dynamic>>();
    } else {
      throw Exception('분석 목록 조회 실패: ${response.statusCode}');
    }
  }

  // 영상 분석 기록 완전 삭제
  static Future<void> deleteAnalysis(String videoId) async {
    final uri = Uri.parse('$baseUrl/$videoId');

    // 서버에 삭제 요청
    final response = await sessionClient.delete(uri);

    switch (response.statusCode) {
      case 204:
        return;

      case 401:
        throw Exception('로그인이 필요합니다.');

      case 404:
        throw Exception('해당 분석 기록을 찾을 수 없습니다.');

      case 409:
        throw Exception('삭제할 수 없습니다. 분석 또는 삭제 작업이 진행 중이거나 기록이 변경됐습니다.');

      default:
        throw Exception('영상 삭제 실패: ${response.statusCode}');
    }
  }
}
