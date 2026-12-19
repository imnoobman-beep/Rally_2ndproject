import 'package:video_player/video_player.dart';

VideoPlayerController openVideo(String path) =>
    VideoPlayerController.networkUrl(Uri.parse(path));
