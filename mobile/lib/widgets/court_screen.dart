import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/court_tracking.dart';
import 'track_results.dart';
import 'court_guide.dart';
import 'background_status.dart';
import '../services/background_analysis.dart';
import 'guest_history.dart';
import '../services/guest_records.dart';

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
  bool doubles = true, inner = true, stop = false;
  bool lite = false, gpu = false, configuring = false;
  bool background = false, autoSaved = false;
  bool saveOnFinish = true, savingRecord = false;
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
      final active = await poseChannel.invokeMethod<bool>('configure', {
        'accelerated': gpu,
        'lite': lite,
      });
      if (!mounted) return;
      if (gpu && active != true) {
        gpu = false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('GPU를 사용할 수 없어 CPU로 분석해요.')),
        );
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => error = e.message ?? '분석 준비에 실패했어요.');
      return;
    } finally {
      if (mounted) setState(() => configuring = false);
    }
    autoSaved = false;
    if (background) {
      setState(() {
        progress = 0;
        error = null;
      });
      final t = await job.run(
        widget.path,
        widget.duration,
        map,
        doubles ? 2 : 1,
      );
      if (!mounted) return;
      setState(() {
        progress = null;
        result = t;
        autoSaved = job.saved;
        error = job.cancelled ? null : job.message;
      });
      return;
    }
    setState(() {
      progress = 0;
      stop = false;
      error = null;
    });
    try {
      final t = await trackVideo(
        widget.path,
        widget.duration,
        map,
        doubles ? 2 : 1,
        () => !mounted || stop,
        (p) => setState(() => progress = p),
      );
      if (!mounted || stop) return;
      final index = t.frames.indexWhere((f) => f.isNotEmpty);
      if (index < 0) {
        error = '가까운 쪽에서 선수를 찾지 못했어요. 기준점을 확인해 주세요.';
      } else {
        if (saveOnFinish) {
          setState(() => savingRecord = true);
          try {
            final box = await GuestRecords.shared.open();
            await GuestRecords.save(box, t, widget.duration, '');
            autoSaved = true;
          } catch (_) {
            error = '자동 저장에 실패했어요. 아래 버튼으로 다시 저장해 주세요.';
          } finally {
            savingRecord = false;
          }
        }
        if (!mounted) return;
        result = t;
      }
    } on Exception {
      error = '영상을 읽거나 분석하지 못했어요. 다시 시도해 주세요.';
    } finally {
      if (mounted) setState(() => progress = null);
    }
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
                      const Text('저장 완료 · 영상분석 → 이 기기의 분석 기록에서 다시 볼 수 있어요.')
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
                    if (background)
                      const BackgroundStatus()
                    else ...[
                      LinearProgressIndicator(value: progress),
                      if (savingRecord)
                        const Text('기기에 기록 저장 중…')
                      else
                        Text('기기에서 분석 중 ${(progress! * 100).floor()}%'),
                      TextButton(
                        onPressed: stop || savingRecord
                            ? null
                            : () => setState(() => stop = true),
                        child: const Text('분석 중단'),
                      ),
                    ],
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
                    SwitchListTile(
                      title: const Text('GPU 가속 (실험용)'),
                      subtitle: const Text(
                        'ARM64 기기에서 Vulkan을 사용해요. 초기화에 실패하면 CPU로 분석해요.',
                      ),
                      value: gpu,
                      onChanged: configuring
                          ? null
                          : (v) => setState(() {
                              gpu = v;
                              if (v) lite = false;
                            }),
                    ),
                    SwitchListTile(
                      title: const Text('빠른 분석 (경량 모델)'),
                      subtitle: const Text(
                        'CPU에서 480 크기로 분석해요. 작은 선수의 위치가 달라질 수 있어요.',
                      ),
                      value: lite,
                      onChanged: configuring
                          ? null
                          : (v) => setState(() {
                              lite = v;
                              if (v) gpu = false;
                            }),
                    ),
                    if (!background)
                      SwitchListTile(
                        title: const Text('분석 기록 자동 저장'),
                        subtitle: const Text(
                          '원본 영상은 저장하지 않아요. 이 기기의 다른 게스트도 기록을 볼 수 있어요.',
                        ),
                        value: saveOnFinish,
                        onChanged: configuring
                            ? null
                            : (v) => setState(() => saveOnFinish = v),
                      ),
                    SwitchListTile(
                      title: const Text('백그라운드 분석 및 자동 저장'),
                      subtitle: const Text(
                        '다른 앱을 쓰거나 화면을 꺼도 계속해요. 앱을 종료하면 중단돼요. 기록은 이 기기의 게스트가 함께 봐요.',
                      ),
                      value: background,
                      onChanged: (v) => setState(() => background = v),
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
