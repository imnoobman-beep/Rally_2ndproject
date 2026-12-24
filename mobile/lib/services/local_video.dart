import 'dart:io';

import 'package:video_player/video_player.dart';

VideoPlayerController openVideo(String path) {
  if (path.startsWith('content://')) {
    return VideoPlayerController.contentUri(Uri.parse(path));
  }
  if (path.startsWith('https://') || path.startsWith('http://')) {
    return VideoPlayerController.networkUrl(Uri.parse(path));
  }
  return VideoPlayerController.file(
    path.startsWith('file:') ? File.fromUri(Uri.parse(path)) : File(path),
  );
}
