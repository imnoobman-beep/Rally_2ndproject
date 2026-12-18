import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

import 'video_upload.dart' as fallback;

Future<Map<String, dynamic>> sendVideo(
  Uri uri,
  XFile video,
  void Function(double)? onProgress,
) async {
  if (!video.path.startsWith('blob:')) {
    return fallback.sendVideo(uri, video, onProgress);
  }
  // Keep the selected file in browser-managed storage.
  final response = await web.window.fetch(video.path.toJS).toDart;
  if (!response.ok) throw StateError('영상 읽기 실패');
  final blob = await response.blob().toDart;
  final data = web.FormData()
    ..append('title', video.name.toJS)
    ..append('file', blob, video.name);
  final req = web.XMLHttpRequest();
  final done = Completer<void>();
  req.open('POST', uri.toString());
  // 로그인 세션 쿠키 포함
req.withCredentials = true;
  req.upload.onprogress = ((web.ProgressEvent event) {
    if (event.lengthComputable && event.total > 0) {
      onProgress?.call(event.loaded / event.total);
    }
  }).toJS;
  req.onloadend = ((web.Event _) => done.complete()).toJS;
  req.send(data);
  await done.future;
  if (req.status != 202) throw Exception('영상 업로드 실패: ${req.status}');
  return jsonDecode(req.responseText) as Map<String, dynamic>;
}
