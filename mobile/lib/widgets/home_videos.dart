import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../design/rally_theme.dart';
import '../theme/app_text.dart';

typedef _Video = ({String title, String id});

class HomeVideos extends StatefulWidget {
  const HomeVideos({super.key, required this.active});

  final bool active;

  @override
  State<HomeVideos> createState() => _HomeVideosState();
}

class _HomeVideosState extends State<HomeVideos> {
  // BWF Development's official Shuttle Time videos.
  final _playerKey = GlobalKey();
  _Video _selected = _featured;
  YoutubePlayerController? _controller;
  static const _featured = (title: '배드민턴 수업과 코트 준비', id: 'AQR0p2cbVAY');
  static const _more = [
    (title: '백핸드 쇼트 서브', id: 'kWnD4bw82Wo'),
    (title: '풍선으로 라켓 컨트롤 연습', id: 'aVXnAuLvgyQ'),
    (title: '균형 잡고 던지기', id: 'li3MLJGbelo'),
  ];

  @override
  void didUpdateWidget(covariant HomeVideos oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) _closePlayer();
  }

  @override
  void dispose() {
    _closePlayer();
    super.dispose();
  }

  void _closePlayer() {
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(controller.close());
  }

  void _play(_Video video) {
    final supported =
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (!supported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이 플랫폼에서 홈 영상 재생을 지원하지 않습니다.')),
      );
      return;
    }
    setState(() {
      _closePlayer();
      _selected = video;
      _controller = YoutubePlayerController.fromVideoId(
        videoId: video.id,
        autoPlay: true,
        params: const YoutubePlayerParams(
          interfaceLanguage: 'ko',
          playsInline: true,
        ),
      );
    });
    final target = _playerKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _featuredPlayer(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = math.max(200.0, constraints.maxWidth * 9 / 16);
      final controller = _controller;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: _playerKey,
            height: height,
            child: controller == null
                ? _card(context, _selected, featured: true)
                : ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        YoutubePlayer(
                          key: ObjectKey(controller),
                          controller: controller,
                          aspectRatio: constraints.maxWidth / height,
                          autoFullScreen: false,
                          enableFullScreenOnVerticalDrag: false,
                        ),
                        YoutubeValueBuilder(
                          controller: controller,
                          builder: (context, value) => value.hasError
                              ? ColoredBox(
                                  color: RallyDesign.surface,
                                  child: const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(16),
                                      child: Text(
                                        '이 영상을 홈에서 재생할 수 없습니다.',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
          ),
          if (controller != null)
            Row(
              children: [
                Expanded(child: Text(_selected.title, style: AppText.item)),
                IconButton(
                  tooltip: '영상 닫기',
                  onPressed: () => setState(_closePlayer),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
        ],
      );
    },
  );

  Widget _card(BuildContext context, _Video video, {bool featured = false}) {
    final radius = BorderRadius.circular(featured ? 18 : 12);
    return Material(
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      color: RallyDesign.surface,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: RallyDesign.stroke),
          gradient: RallyDesign.glassGradient,
        ),
        child: InkWell(
          onTap: () => _play(video),
          child: Semantics(
            label: '${video.title} · 홈에서 재생',
            button: true,
            excludeSemantics: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  'https://i.ytimg.com/vi/${video.id}/hqdefault.jpg',
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => featured
                      ? Image.asset(
                          RallyDesign.analysis,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        )
                      : const SizedBox.shrink(),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x0f08120d),
                        Color(0x10121e16),
                        Color(0xf508120d),
                      ],
                      stops: [0, .48, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(featured ? 16 : 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Center(
                          child: Icon(
                            Icons.play_circle_fill_rounded,
                            size: featured ? 58 : 32,
                            color: RallyDesign.lime,
                          ),
                        ),
                      ),
                      if (featured)
                        const Text(
                          'BWF Shuttle Time',
                          style: TextStyle(color: RallyDesign.green),
                        ),
                      Text(
                        video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: (featured ? AppText.subtitle : AppText.item)
                            .copyWith(color: RallyDesign.text),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _featuredPlayer(context),
      const SizedBox(height: 10),
      SizedBox(
        height: 124,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              ...ScrollConfiguration.of(context).dragDevices,
              PointerDeviceKind.mouse,
            },
          ),
          child: ListView.separated(
            key: const PageStorageKey('home-recommended-videos'),
            primary: false,
            scrollDirection: Axis.horizontal,
            itemCount: _more.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) =>
                SizedBox(width: 156, child: _card(context, _more[index])),
          ),
        ),
      ),
    ],
  );
}
