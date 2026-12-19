import 'package:material_ui/material_ui.dart';

import '../services/court_tracking.dart';
import 'player_report_card.dart';

void mark(Canvas c, Offset p, Color color, String text) {
  c.drawCircle(p, 11, Paint()..color = color);
  final label = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        color: Colors.black,
        fontSize: 12,
        fontWeight: FontWeight.bold,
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

class TrackResults extends StatefulWidget {
  final CourtTracker tracker;
  const TrackResults({super.key, required this.tracker});
  @override
  State<TrackResults> createState() => _TrackResultsState();
}

class _TrackResultsState extends State<TrackResults> {
  late int index = widget.tracker.frames
      .indexWhere((f) => f.isNotEmpty)
      .clamp(0, widget.tracker.frames.length - 1);
  @override
  Widget build(BuildContext context) {
    final frames = widget.tracker.frames;
    return Column(
      children: [
        PlayerReportCard(
          key: ObjectKey(widget.tracker),
          tracker: widget.tracker,
        ),
        const SizedBox(height: 16),
        Text(
          '전체 ${frames.length}개 시점 중 ${frames.where((f) => f.isNotEmpty).length}개에서 감지',
        ),
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.49,
          child: AspectRatio(
            aspectRatio: 6.1 / (widget.tracker.nearOnly ? 6.7 : 13.4),
            child: CustomPaint(
              painter: _MapPainter(frames, index, widget.tracker.nearOnly),
            ),
          ),
        ),
        Slider(
          value: index.toDouble(),
          max: (frames.length - 1).toDouble(),
          onChanged: (v) => setState(() => index = v.round()),
        ),
        Text('${(index * stepMs / 1000).toStringAsFixed(2)}초 · 최근 3초 이동 경로'),
        if (frames[index].isEmpty) const Text('이 시점에는 감지된 선수가 없어요.'),
        for (final entry in frames[index].entries)
          Text(
            'P${entry.key}   가로 ${entry.value.dx.toStringAsFixed(2)} m   세로 ${entry.value.dy.toStringAsFixed(2)} m',
          ),
        const Text('먼 쪽 왼쪽 모서리 기준 추정값이에요. 선수가 겹치면 번호가 바뀔 수 있어요.'),
      ],
    );
  }
}
