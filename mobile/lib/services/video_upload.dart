import 'dart:convert';

import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

Future<Map<String, dynamic>> sendVideo(
  Uri uri,
  XFile video,
  void Function(double)? onProgress,
) async {
  //multipart 요청 생성
  final request = http.MultipartRequest('POST', uri);

  //영상 제목 전달
  request.fields['title'] = video.name;

  //영상 파일 첨부
  request.files.add(
    http.MultipartFile(
      'file',
      video.openRead(),
      await video.length(),
      filename: video.name,
    ),
  );
  //서버에 요청 전송
  final response = await sessionClient.send(request);
  //응답 데이터 가져오기
  final body = await response.stream.bytesToString();
  //분석요청 성공
  if (response.statusCode == 202) {
    return jsonDecode(body);
  } else {
    throw Exception('영상 업로드 실패:${response.statusCode}');
  }
}
