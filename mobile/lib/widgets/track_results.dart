import '../theme/app_text.dart';

import 'dart:math' as math;

import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../services/local_video.dart'
    if (dart.library.js_interop) '../services/local_video_web.dart';

import 'package:material_ui/material_ui.dart';

import '../services/court_tracking.dart';
import 'player_report_card.dart';

void mark(Canvas c, Offset p, Color color, String text) {
  c.drawCircle(p, 11, Paint()..color = color);
  final label = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        fontFamily: AppText.family,
        fontSize: AppText.detailSize,
        fontWeight: AppText.detailWeight,
        color: Colors.black,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  label.paint(c, p - Offset(label.width / 2, label.height / 2));
}

class _MapPainter extends CustomPainter {
  final List<Map<int, Offset>> frames;
  final int index;
  final bool nearOnly;
  _MapPainter(this.frames, this.index, this.nearOnly);
  @override
  void paint(Canvas c, Size s) {
    final rect = Offset.zero & s;
    c.drawRect(rect, Paint()..color = const Color(0xff123e2c));
    final top = nearOnly ? 6.7 : 0.0;
    Offset xy(Offset p) =>
        p.translate(0, -top).scale(s.width / 6.1, s.height / (13.4 - top));
    c.save();
    c.clipRect(rect);
    final line = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.5;
    void segment(double x, double y, double u, double v) =>
        c.drawLine(xy(Offset(x, y)), xy(Offset(u, v)), line);
    for (final x in [0.46, 5.64]) {
      segment(x, 0, x, 13.4);
    }
    for (final y in [0.76, 4.72, 8.68, 12.64]) {
      segment(0, y, 6.1, y);
    }
    segment(3.05, 0, 3.05, 4.72);
    segment(3.05, 8.68, 3.05, 13.4);
    line.color = Colors.yellow;
    segment(0, 6.7, 6.1, 6.7);
    const colors = [
      Colors.cyanAccent,
      Colors.orangeAccent,
      Colors.limeAccent,
      Colors.pinkAccent,
    ];
    for (int j = index - 11; j <= index; j++) {
      if (j <= 0) continue;
      frames[j].forEach((id, p) {
        final prev = frames[j - 1][id];
        if (prev != null) {
          c.drawLine(
            xy(prev),
            xy(p),
            Paint()
              ..color = colors[id - 1]
              ..strokeWidth = 3,
          );
        }
      });
    }
    c.restore();
    frames[index].forEach((id, p) => mark(c, xy(p), colors[id - 1], 'P$id'));
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.nearOnly != nearOnly || old.index != index || old.frames != frames;
}

class TrackResults extends StatelessWidget {
  final CourtTracker tracker;
  final String? videoPath;
  final int durationMs;
  const TrackResults({
    super.key,
    required this.tracker,
    this.videoPath,
    required this.durationMs,
  });

  @override
  Widget build(BuildContext context) {
    final frames = tracker.frames;
    if (frames.isEmpty) return const Text('표시할 분석 기록이 없어요.');
    return Column(
      children: [
        _Replay(
          key: ObjectKey(tracker),
          tracker: tracker,
          path: videoPath,
          durationMs: durationMs,
        ),
        const SizedBox(height: 16),
        Text(
          '전체 ${frames.length}개 시점 중 ${frames.where((f) => f.isNotEmpty).length}개에서 감지',
        ),
      ],
    );
  }
}

class _Replay extends StatefulWidget {
  final CourtTracker tracker;
  final String? path;
  final int durationMs;
  const _Replay({
    super.key,
    required this.tracker,
    required this.path,
    required this.durationMs,
  });
  @override
  State<_Replay> createState() => _ReplayState();
}

class _ReplayState extends State<_Replay> {
  Widget report() {
    final data = widget.tracker;
    return Column(
      children: [
        Text(
          '전체 영상 · 분석 시간 ${(math.min(end, data.frames.length * stepMs) / 1000).toStringAsFixed(1)}초',
        ),
        PlayerReportCard(
          key: ObjectKey(data),
          tracker: data,
          onChat: () {
            player?.pause();
          },
        ),
      ],
    );
  }

  VideoPlayerController? player;
  bool busy = false;
  bool seeking = false;
  bool showFlight = true;
  String? error;
  int ms = 0;
  int? drag;
  int get end => widget.durationMs > 0
      ? widget.durationMs
      : widget.tracker.frames.length * stepMs;

  @override
  void initState() {
    super.initState();
    if (widget.path != null) load(widget.path);
  }

  Future<void> load(String? path) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    VideoPlayerController? candidate;
    try {
      if (path == null) {
        final picked = await ImagePicker().pickVideo(
          source: ImageSource.gallery,
        );
        if (!mounted || picked == null) return;
        path = picked.path;
      }
      final c = candidate = openVideo(path);
      await c.initialize();
      if (!mounted) return;
      if ((c.value.duration.inMilliseconds - end).abs() > stepMs) {
        error = '영상 길이가 기록과 달라요. 분석한 원본을 선택해 주세요.';
        return;
      }
      if (ms > 0) await c.seekTo(Duration(milliseconds: ms));
      if (!mounted) return;
      player = c;
      candidate = null;
      c.addListener(sync);
    } catch (_) {
      error = '영상을 열 수 없어요. 원본을 다시 선택해 주세요.';
    } finally {
      await candidate?.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  void sync() {
    final c = player;
    if (!mounted || c == null) return;
    if (c.value.hasError) {
      c.removeListener(sync);
      player = null;
      c.dispose();
      setState(() => error = '영상 재생이 중단됐어요. 원본을 다시 선택해 주세요.');
      return;
    }
    if (drag != null || seeking) return;
    final position = c.value.position.inMilliseconds.clamp(0, end);
    setState(() => ms = position);
  }

  Future<void> seek(int target) async {
    if (seeking || busy) return;
    final c = player;
    setState(() {
      drag = null;
      ms = target.clamp(0, end);
      seeking = true;
    });
    try {
      await c?.seekTo(Duration(milliseconds: ms));
    } catch (_) {
      if (mounted) error = '이 시점으로 이동할 수 없어요.';
    } finally {
      if (mounted) setState(() => seeking = false);
    }
  }

  @override
  void dispose() {
    player?.removeListener(sync);
    player?.dispose();
    super.dispose();
  }

  String clock(int t) =>
      '${(t ~/ 60000).toString().padLeft(2, "0")}:${(t ~/ 1000 % 60).toString().padLeft(2, "0")}';

  @override
  Widget build(BuildContext context) {
    final frames = widget.tracker.frames;
    final t = drag ?? ms;
    final index = (t ~/ stepMs).clamp(0, frames.length - 1);
    final c = player;
    final enabled = !busy && !seeking;
    final map = AspectRatio(
      aspectRatio: 6.1 / (widget.tracker.nearOnly ? 6.7 : 13.4),
      child: CustomPaint(
        painter: _MapPainter(frames, index, widget.tracker.nearOnly),
      ),
    );
    final flight = widget.tracker.shuttle;
    final controls = Column(
      children: [
        if (c != null && flight.points.isNotEmpty)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: Text(
                  flight.courtFiltered ? '선택 코트 셔틀콕 추정' : '셔틀콕 추정 · 코트 미구분',
                ),
                selected: showFlight,
                onSelected: (v) => setState(() => showFlight = v),
              ),
              TextButton(
                onPressed: !enabled
                    ? null
                    : () async {
                        final starts = flight.points.where((p) => p.start);
                        final next = starts.firstWhere(
                          (p) => p.ms > t + 100,
                          orElse: () => starts.first,
                        );
                        await c.pause();
                        if (!mounted) return;
                        setState(() => showFlight = true);
                        await seek(next.ms + 90);
                      },
                child: const Text('다음 궤적 보기'),
              ),
            ],
          )
        else if (c != null)
          Text(
            flight.sampled
                ? '확실하게 이어지는 셔틀콕 후보를 찾지 못했어요.'
                : '이 기록에는 셔틀콕 정보가 없어요. 이전 기록이거나 지원하지 않는 영상 형식일 수 있어요.',
          ),
        Slider(
          value: t.toDouble(),
          max: end.toDouble(),
          onChanged: enabled ? (v) => setState(() => drag = v.round()) : null,
          onChangeEnd: (v) => seek(v.round()),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: '10초 전',
              icon: const Icon(Icons.replay_10),
              onPressed: enabled ? () => seek(t - 10000) : null,
            ),
            if (c != null)
              IconButton(
                tooltip: c.value.isPlaying ? '일시정지' : '재생',
                icon: Icon(
                  c.value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                  size: 32,
                ),
                onPressed: enabled
                    ? () async {
                        try {
                          if (c.value.isPlaying) {
                            await c.pause();
                          } else {
                            await c.play();
                          }
                        } catch (_) {
                          if (mounted) setState(() => error = '재생할 수 없어요.');
                        }
                      }
                    : null,
              ),
            IconButton(
              tooltip: '10초 후',
              icon: const Icon(Icons.forward_10),
              onPressed: enabled ? () => seek(t + 10000) : null,
            ),
            Text('${clock(t)} / ${clock(end)}'),
          ],
        ),
      ],
    );
    return Column(
      children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null) Text(error!),
        if (c == null && !busy)
          OutlinedButton.icon(
            icon: const Icon(Icons.video_library_outlined),
            onPressed: () => load(null),
            label: const Text('원본 영상 연결'),
          ),
        LayoutBuilder(
          builder: (_, box) {
            final wide = box.maxWidth >= 620 && c != null;
            final height = (MediaQuery.sizeOf(context).height * .39).clamp(
              160.0,
              340.0,
            );
            final court = SizedBox(
              height: height,
              child: Center(child: map),
            );
            if (c == null) return Column(children: [controls, court]);
            final video = ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox(
                  width: double.infinity,
                  height: wide
                      ? height
                      : (box.maxWidth / c.value.aspectRatio).clamp(
                          100.0,
                          height,
                        ),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: c.value.aspectRatio,
                      child: CustomPaint(
                        foregroundPainter: showFlight
                            ? _FlightPainter(flight.trail(t))
                            : null,
                        child: VideoPlayer(c),
                      ),
                    ),
                  ),
                ),
              ),
            );
            if (wide) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(flex: 2, child: video),
                      const SizedBox(width: 12),
                      Expanded(child: court),
                    ],
                  ),
                  controls,
                ],
              );
            }
            return Column(children: [video, controls, court]);
          },
        ),

        const Text('최근 3초 이동 경로'),
        if (frames[index].isEmpty) const Text('이 시점에는 감지된 선수가 없어요.'),
        for (final e in frames[index].entries)
          Text(
            'P${e.key}   가로 ${e.value.dx.toStringAsFixed(2)} m   세로 ${e.value.dy.toStringAsFixed(2)} m',
          ),
        const Text('먼 쪽 왼쪽 모서리 기준 추정값이에요. 선수가 겹치면 번호가 바뀔 수 있어요.'),
        report(),
      ],
    );
  }
}

class _FlightPainter extends CustomPainter {
  final List<Offset> trail;
  _FlightPainter(this.trail);
  @override
  void paint(Canvas canvas, Size size) {
    if (trail.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final pts = [
      for (final p in trail) Offset(p.dx * size.width, p.dy * size.height),
    ];
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    for (int i = 1; i < pts.length; i++) {
      line.color = Colors.yellow.withAlpha(
        (230 * (1 - i / pts.length)).round(),
      );
      canvas.drawLine(pts[i - 1], pts[i], line);
    }
    line.style = PaintingStyle.stroke;
    line.color = Colors.black87;
    line.strokeWidth = 4;
    canvas.drawCircle(pts.first, 7, line);
    line.color = Colors.yellow;
    line.strokeWidth = 2;
    canvas.drawCircle(pts.first, 7, line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlightPainter old) =>
      trail.isNotEmpty || old.trail.isNotEmpty;
}
