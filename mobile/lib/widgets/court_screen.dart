import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/court_tracking.dart';
import 'track_results.dart';
import 'court_guide.dart';
import 'background_status.dart';
import '../services/background_analysis.dart';
import 'guest_history.dart';

class CourtScreen extends StatefulWidget {
  final String path;
  final int ms, duration;
  const CourtScreen({
    super.key,
    required this.path,
    required this.ms,
    required this.duration,
  });
  @override
  State<CourtScreen> createState() => _CourtScreenState();
}

class _CourtScreenState extends State<CourtScreen> {
  final corners = <Offset>[];
  late final preview = poseChannel.invokeMapMethod<String, dynamic>('preview', {
    'path': widget.path,
    'ms': widget.ms,
  });
  bool doubles = true, inner = true;
  bool configuring = false, autoSaved = false;
  double? progress;
  String? error;
  CourtTracker? result;

  int drag = -1;

  Future<void> inspect(CourtMap map) async {
    final sample = await preview;
    if (!mounted || sample == null) return;
    final limit = doubles ? 2 : 1;
    final path = widget.path;
    final ms = widget.ms;
    Future<List<Offset>> locate() async {
      try {
        final data = await poseChannel.invokeMapMethod<String, dynamic>(
          'sample',
          {'path': path, 'ms': ms},
        );
        final feet = <Offset, Offset>{};
        for (final pair in data!['feet'] as List) {
          final pixel = Offset(pair[0], pair[1]);
          final point = map.project(pixel);
          if (point.isFinite) feet[point] = pixel;
        }
        final tracker = CourtTracker(limit, nearOnly: true)
          ..add(feet.keys.toList());
        return [for (final p in tracker.frames.single.values) feet[p]!];
      } finally {
        await poseChannel.invokeMethod('release', {'path': path, 'ms': 0});
      }
    }

    final request = locate();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가까운 쪽 선수 확인'),
        content: SizedBox(
          width: 720,
          child: FutureBuilder<List<Offset>>(
            future: request,
            builder: (context, s) {
              if (s.hasError) return const Text('장면을 읽지 못했어요.');
              if (!s.hasData) return const LinearProgressIndicator();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: AspectRatio(
                      aspectRatio: sample['ratio'],
                      child: CustomPaint(
                        foregroundPainter: _Corners(s.data!, players: true),
                        child: Image.memory(
                          sample['image'] as Uint8List,
                          fit: BoxFit.fill,
                        ),
                      ),
                    ),
                  ),
                  Text('가까운 쪽 ${s.data!.length}명 감지'),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  Future<void> run(CourtMap map) async {
    final job = BackgroundAnalysis.shared;
    if (job.running) {
      setState(() => error = '이미 분석 중인 영상이 있어요. 영상분석 탭에서 확인하세요.');
      return;
    }
    if (configuring) return;
    setState(() => configuring = true);
    try {
      try {
        await poseChannel.invokeMethod<bool>('configure', const {
          'accelerated': false,
          'lite': true,
        });
      } on PlatformException {
        // If the optional lightweight model fails to load, use the same
        // full CPU model that the video preview and scene inspection use.
        if (!mounted) return;
        await poseChannel.invokeMethod<bool>('configure', const {
          'accelerated': false,
          'lite': false,
        });
      }
      if (!mounted) return;
    } on PlatformException catch (e) {
      if (mounted) setState(() => error = e.message ?? '분석 준비에 실패했어요.');
      return;
    } finally {
      if (mounted) setState(() => configuring = false);
    }
    autoSaved = false;

    setState(() {
      progress = 0;
      error = null;
    });
    final t = await job.run(widget.path, widget.duration, map, doubles ? 2 : 1);
    if (!mounted) return;
    setState(() {
      progress = null;
      result = t;
      autoSaved = job.saved;
      error = job.cancelled ? null : job.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final map = CourtMap.fit(corners, inner: inner);
    final frames = result?.frames;
    return Scaffold(
      appBar: AppBar(title: Text(frames == null ? '코트 설정' : '선수 이동 경로')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                children: [
                  if (frames != null) ...[
                    if (autoSaved)
                      Text(error ?? '기기에 저장했어요.')
                    else ...[
                      if (error != null) Text(error!),
                      SaveGuestRecord(
                        tracker: result!,
                        duration: widget.duration,
                      ),
                    ],
                    TrackResults(
                      tracker: result!,
                      videoPath: widget.path,
                      durationMs: widget.duration,
                    ),
                    TextButton(
                      onPressed: () => setState(() => result = null),
                      child: const Text('코트 다시 맞추기'),
                    ),
                  ] else if (progress != null) ...[
                    const SizedBox(height: 32),
                    const BackgroundStatus(),
                  ] else ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final d in [false, true])
                          ChoiceChip(
                            label: Text(d ? '복식' : '단식'),
                            selected: doubles == d,
                            onSelected: (_) => setState(() => doubles = d),
                          ),
                        for (final i in [true, false])
                          ChoiceChip(
                            label: Text(i ? '안쪽 사각형' : '복식 외곽선'),
                            selected: inner == i,
                            onSelected: (_) => setState(() {
                              inner = i;
                              corners.clear();
                            }),
                          ),
                      ],
                    ),
                    Text(
                      doubles ? '카메라에 가까운 쪽 2명을 추적해요.' : '카메라에 가까운 쪽 1명을 추적해요.',
                    ),
                    const SizedBox(height: 8),
                    CourtGuide(inner: inner, placed: corners.length),
                    const SizedBox(height: 12),
                    FutureBuilder<Map<String, dynamic>?>(
                      future: preview,
                      builder: (context, s) {
                        if (s.hasError) {
                          return const Text('장면을 읽지 못했어요. 다른 시점에서 시도해 주세요.');
                        }
                        if (!s.hasData) {
                          return const CircularProgressIndicator();
                        }
                        return AspectRatio(
                          aspectRatio: s.data!['ratio'],
                          child: LayoutBuilder(
                            builder: (context, c) {
                              final size = c.biggest;
                              Offset norm(Offset p) => Offset(
                                (p.dx / size.width).clamp(0.0, 1.0),
                                (p.dy / size.height).clamp(0.0, 1.0),
                              );
                              return GestureDetector(
                                onTapUp: (e) {
                                  if (corners.length < 4) {
                                    setState(
                                      () => corners.add(norm(e.localPosition)),
                                    );
                                  }
                                },
                                onPanDown: (e) {
                                  drag = -1;
                                  var distance = 32.0;
                                  for (int j = 0; j < corners.length; j++) {
                                    final d =
                                        (corners[j].scale(
                                                  size.width,
                                                  size.height,
                                                ) -
                                                e.localPosition)
                                            .distance;
                                    if (d < distance) {
                                      drag = j;
                                      distance = d;
                                    }
                                  }
                                },
                                onPanUpdate: (e) {
                                  if (drag >= 0 && drag < corners.length) {
                                    setState(
                                      () =>
                                          corners[drag] = norm(e.localPosition),
                                    );
                                  }
                                },
                                child: CustomPaint(
                                  foregroundPainter: _Corners(List.of(corners)),
                                  child: Image.memory(
                                    s.data!['image'] as Uint8List,
                                    fit: BoxFit.fill,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                    if (corners.length == 4 && map == null)
                      const Text('점이 겹치거나 순서가 달라요. 시계 방향으로 찍어 주세요.'),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        '빠른 분석은 다른 앱을 사용해도 계속돼요. 완료되면 영상 사본과 기록이 이 기기에 저장되며 다른 사용자(회원·게스트)도 볼 수 있어요.',
                      ),
                    ),
                    if (error != null) Text(error!),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: corners.isEmpty
                              ? null
                              : () => setState(() {
                                  corners.removeLast();
                                }),
                          child: const Text('한 점 취소'),
                        ),
                        OutlinedButton(
                          onPressed: map == null || configuring
                              ? null
                              : () => inspect(map),
                          child: const Text('현재 장면 확인'),
                        ),
                        FilledButton(
                          onPressed: map == null || configuring
                              ? null
                              : () => run(map),
                          child: Text('전체 영상 분석 (${corners.length}/4)'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Corners extends CustomPainter {
  final List<Offset> points;
  final bool players;
  _Corners(this.points, {this.players = false});
  @override
  void paint(Canvas c, Size s) {
    final pts = points.map((p) => p.scale(s.width, s.height)).toList();
    if (!players && pts.length > 1) {
      c.drawPath(
        Path()..addPolygon(pts, pts.length == 4),
        Paint()
          ..color = Colors.cyanAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    for (int i = 0; i < pts.length; i++) {
      mark(c, pts[i], Colors.yellow, '${i + 1}');
    }
  }

  @override
  bool shouldRepaint(_Corners old) => true;
}
