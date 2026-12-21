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
  final request = http.MultipartRequest('POST', uri);
  request.fields['title'] = video.name;

  final size = await video.length();
  if (size == 0) {
    throw Exception('빈 영상 파일입니다.');
  }
  var sent = 0;
  final stream = video.openRead().map((chunk) {
    sent += chunk.length;
    onProgress?.call((sent / size).clamp(0.0, 1.0).toDouble());
    return chunk;
  });
  request.files.add(
    http.MultipartFile('file', stream, size, filename: video.name),
  );

  final response = await sessionClient.send(request);
  final body = await response.stream.bytesToString();
  if (response.statusCode == 202) {
    return jsonDecode(body) as Map<String, dynamic>;
  }
  if (response.statusCode == 401) {
    throw Exception('로그인 세션이 만료되었습니다. 다시 로그인해 주세요. (401)');
  }
  if (response.statusCode == 413) {
    throw Exception('영상이 서버 업로드 용량 제한을 초과했습니다. (413)');
  }
  throw Exception('영상 업로드 실패: HTTP ${response.statusCode}');
}
