import '../theme/app_text.dart';

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 앱을 처음 실행할 때만 표시되는 RALLY 시작 화면.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.loginBuilder, this.ready});

  final WidgetBuilder loginBuilder;

  /// 다음 화면을 정하기 전에 기다릴 작업(로그인 유지 확인).
  final Future<void>? ready;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  // [스플래시 시간 설정] 전체 표시 2초, 제목 효과 1초.
  static const _totalTime = Duration(milliseconds: 2000);
  static const _titleTime = 1000.0;
  static const _revealTime = 600.0;
  static const _zoomPeakTime = 780.0;
  static const _zoomScale = 1.045;
  static const _asset = 'assets/rally-splash.png';

  late final AnimationController _animation;
  _SplashArt? _art;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: _totalTime,
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener(_onStatus);
    _loadArtwork();
  }

  Future<void> _loadArtwork() async {
    _SplashArt? art;
    try {
      art = await _SplashArt.load(_asset);
    } catch (error) {
      // 이미지 로딩 오류가 발생해도 로그인 화면으로 이동할 수 있도록 처리.
      debugPrint('RALLY 스플래시 이미지 로딩 실패: $error');
    }
    if (!mounted) {
      art?.dispose();
      return;
    }
    setState(() {
      _art = art;
      _ready = true;
    });
    // 이미지 준비 이후 첫 프레임부터 2초를 계산합니다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _animation.forward();
    });
  }

  Future<void> _onStatus(AnimationStatus status) async {
    if (status != AnimationStatus.completed || !mounted) return;
    await widget.ready;
    if (!mounted) return;
    // [로그인 화면 이동] 정확히 2초 후 시작 화면을 교체합니다.
    // 뒤로 가기를 눌러도 스플래시 화면이 다시 나오지 않습니다.
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (context, _, _) => widget.loginBuilder(context),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
  }

  @override
  void dispose() {
    _animation.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final art = _art;
    return Scaffold(
      backgroundColor: const Color(0xff060f14),
      body: Center(
        child: !_ready
            ? const SizedBox.shrink()
            : art == null
            ? const Text(
                'Rally',
                style: TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.titleSize,
                  fontWeight: AppText.titleWeight,
                  fontStyle: FontStyle.italic,
                  color: Color(0xffd5f347),
                ),
              )
            // [화면 크기] 원본 비율을 유지하여 제목/셔틀콕이 잘리지 않게 표시.
            : FittedBox(
                fit: BoxFit.contain,
                child: AnimatedBuilder(
                  animation: _animation,
                  builder: (context, _) {
                    final elapsed = reduceMotion
                        ? _titleTime
                        : _animation.value * _totalTime.inMilliseconds;
                    // [제목 효과 1] 0~600ms: 좌측에서 우측으로 드러남.
                    final reveal = Curves.easeOutCubic.transform(
                      (elapsed / _revealTime).clamp(0.0, 1.0),
                    );
                    // [제목 효과 2] 600~780ms: 약 4.5% 확대.
                    // [제목 효과 3] 780~1000ms: 원래 크기로 복귀.
                    final double scale;
                    if (elapsed <= _revealTime || elapsed >= _titleTime) {
                      scale = 1;
                    } else if (elapsed <= _zoomPeakTime) {
                      final t =
                          (elapsed - _revealTime) /
                          (_zoomPeakTime - _revealTime);
                      scale = ui.lerpDouble(
                        1,
                        _zoomScale,
                        Curves.easeOut.transform(t),
                      )!;
                    } else {
                      final t =
                          (elapsed - _zoomPeakTime) /
                          (_titleTime - _zoomPeakTime);
                      scale = ui.lerpDouble(
                        _zoomScale,
                        1,
                        Curves.easeInOut.transform(t),
                      )!;
                    }
                    return CustomPaint(
                      size: Size(
                        art.original.width.toDouble(),
                        art.original.height.toDouble(),
                      ),
                      painter: _SplashPainter(
                        art: art,
                        reveal: reveal,
                        scale: scale,
                        settled: elapsed >= _titleTime,
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

/// 원본 이미지에 이미 포함되어 있는 Rally 로고만 애니메이션 레이어로 분리.
/// 원본 파일은 수정하지 않으며, 1초 후에는 원본 이미지를 그대로 표시합니다.
class _SplashArt {
  _SplashArt(this.original, this.background, this.title, this.titleRect);

  final ui.Image original;
  final ui.Image? background;
  final ui.Image? title;
  final Rect titleRect;

  static Future<_SplashArt> load(String asset) async {
    final source = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(
      source.buffer.asUint8List(source.offsetInBytes, source.lengthInBytes),
    );
    final original = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      return await _splitTitle(original);
    } catch (error) {
      // 브라우저에서 픽셀 분리가 지원되지 않아도 원본 이미지는 유지합니다.
      debugPrint('RALLY 제목 레이어 분리 실패: $error');
      return _SplashArt(original, null, null, Rect.zero);
    }
  }

  static Future<ui.Image> _decode(Uint8List pixels, int width, int height) {
    final result = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      result.complete,
    );
    return result.future;
  }

  static Future<_SplashArt> _splitTitle(ui.Image original) async {
    final width = original.width;
    final height = original.height;
    final sourceData = (await original.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    final source = sourceData.buffer.asUint8List();
    final background = Uint8List.fromList(source);

    // [제목 위치] 첨부한 원본(942 x 1669)에서 Rally 로고가 위치한 범위.
    // 원본의 비율을 기준으로 좌표를 환산하므로 이미지 크기가 달라도 대응.
    final sx = width / 942;
    final sy = height / 1669;
    final left = (280 * sx).floor();
    final top = (942 * sy).floor();
    final bottom = (1241 * sy).ceil().clamp(top + 1, height);
    final tw = width - left;
    final th = bottom - top;
    final logo = Uint8List(tw * th * 4);
    final mask = Uint8List(tw * th);

    // 로고 주변의 빛줄기와 셔틀콕은 분리 영역에서 제외합니다.
    final outline = <Offset>[
      const Offset(285, 1040),
      const Offset(340, 1000),
      const Offset(414, 977),
      const Offset(500, 970),
      const Offset(570, 981),
      const Offset(615, 1026),
      const Offset(650, 1024),
      const Offset(710, 950),
      const Offset(820, 948),
      const Offset(815, 995),
      const Offset(872, 1004),
      const Offset(942, 1080),
      const Offset(942, 1121),
      const Offset(865, 1117),
      const Offset(830, 1132),
      const Offset(775, 1180),
      const Offset(700, 1190),
      const Offset(635, 1179),
      const Offset(390, 1240),
      const Offset(378, 1225),
      const Offset(380, 1208),
      const Offset(292, 1204),
      const Offset(296, 1155),
      const Offset(314, 1100),
      const Offset(285, 1082),
    ];
    // 각 행의 로고 영역과 밝은 문자 픽셀을 계산합니다.
    for (var y = 0; y < th; y++) {
      final py = (y + top) / sy;
      final cuts = <double>[];
      for (var i = 0; i < outline.length; i++) {
        final a = outline[i];
        final b = outline[(i + 1) % outline.length];
        if ((a.dy > py) == (b.dy > py)) continue;
        cuts.add(a.dx + (b.dx - a.dx) * (py - a.dy) / (b.dy - a.dy));
      }
      cuts.sort();
      for (var i = 0; i + 1 < cuts.length; i += 2) {
        final start = (cuts[i] * sx - left).floor().clamp(0, tw);
        final end = (cuts[i + 1] * sx - left).ceil().clamp(0, tw);
        for (var x = start; x < end; x++) {
          final p = ((y + top) * width + x + left) * 4;
          if (source[p + 1] >= 66 && (source[p] >= 42 || source[p + 2] >= 65)) {
            mask[y * tw + x] = 1;
          }
        }
      }
    }
    // 글씨 가장자리의 안티앨리어싱 픽셀까지 포함하도록 마스크 확장.
    final expanded = Uint8List.fromList(mask);
    for (var y = 1; y < th - 1; y++) {
      for (var x = 1; x < tw - 1; x++) {
        final p = y * tw + x;
        if (mask[p] == 0) continue;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            expanded[(y + dy) * tw + x + dx] = 1;
          }
        }
      }
    }
    // 글씨 뒤의 어두운 배경을 인접 픽셀로 보완하고 투명 제목 레이어 생성.
    for (var y = 0; y < th; y++) {
      var x = 0;
      while (x < tw) {
        if (expanded[y * tw + x] == 0) {
          x++;
          continue;
        }
        final a = x;
        while (x < tw && expanded[y * tw + x] != 0) {
          x++;
        }
        final b = x;
        final row = ((top + y) * width + left) * 4;
        final p0 = row + (a > 0 ? a - 1 : a) * 4;
        final p1 = b < tw ? row + b * 4 : p0;
        for (var k = a; k < b; k++) {
          final p = row + k * 4;
          final q = (y * tw + k) * 4;
          final t = (k - a + 1) / (b - a + 1);
          var alpha = 0.0;
          for (var channel = 0; channel < 3; channel++) {
            final base = ui
                .lerpDouble(source[p0 + channel], source[p1 + channel], t)!
                .round();
            background[p + channel] = base;
            final delta = source[p + channel] - base;
            final needed = delta >= 0
                ? delta / (255 - base).clamp(1, 255)
                : -delta / base.clamp(1, 255);
            if (needed > alpha) alpha = needed;
          }
          alpha = (alpha * 1.25).clamp(0.0, 1.0);
          final aByte = (alpha * 255).round();
          // rawRgba는 premultiplied alpha 형식으로 보존합니다.
          for (var c = 0; c < 3; c++) {
            logo[q + c] = (source[p + c] - (1 - alpha) * background[p + c])
                .round()
                .clamp(0, aByte);
          }
          logo[q + 3] = aByte;
        }
      }
    }
    final backgroundImage = await _decode(background, width, height);
    try {
      final titleImage = await _decode(logo, tw, th);
      return _SplashArt(
        original,
        backgroundImage,
        titleImage,
        Rect.fromLTWH(
          left.toDouble(),
          top.toDouble(),
          tw.toDouble(),
          th.toDouble(),
        ),
      );
    } catch (_) {
      backgroundImage.dispose();
      rethrow;
    }
  }

  void dispose() {
    original.dispose();
    background?.dispose();
    title?.dispose();
  }
}

class _SplashPainter extends CustomPainter {
  const _SplashPainter({
    required this.art,
    required this.reveal,
    required this.scale,
    required this.settled,
  });

  final _SplashArt art;
  final double reveal;
  final double scale;
  final bool settled;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.high;
    // [최종 상태] 효과 종료 후에는 첨부 원본을 그대로 그립니다.
    final background = art.background;
    final title = art.title;
    if (settled || background == null || title == null) {
      canvas.drawImage(art.original, Offset.zero, paint);
      return;
    }
    canvas.drawImage(background, Offset.zero, paint);
    final rect = art.titleRect;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // 제목 오른쪽을 기준으로 확대해 이미지 끝의 밑줄이 잘리지 않도록 합니다.
    final anchor = rect.centerRight;
    canvas.translate(anchor.dx, anchor.dy);
    canvas.scale(scale);
    canvas.translate(-anchor.dx, -anchor.dy);
    canvas.clipRect(
      Rect.fromLTWH(rect.left, rect.top, rect.width * reveal, rect.height),
    );
    canvas.drawImage(title, rect.topLeft, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SplashPainter oldDelegate) =>
      oldDelegate.art != art ||
      oldDelegate.reveal != reveal ||
      oldDelegate.scale != scale ||
      oldDelegate.settled != settled;
}
