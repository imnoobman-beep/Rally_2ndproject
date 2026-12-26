import '../theme/app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../services/court_tracking.dart';

class CourtGuide extends StatelessWidget {
  final bool inner;
  final int placed;
  const CourtGuide({super.key, required this.inner, required this.placed});

  static const order = ['먼 쪽 왼쪽', '먼 쪽 오른쪽', '가까운 쪽 오른쪽', '가까운 쪽 왼쪽'];

  @override
  Widget build(BuildContext context) {
    final hint = inner
        ? '안쪽 세로선과 네트 앞뒤의 짧은 서비스라인이 만나는 곳을 찍어요.'
        : '복식 코트의 가장 바깥쪽 모서리 네 곳을 찍어요.';
    return Column(
      children: [
        const Text(
          '예시 · 영상 속 코트 바닥에 1번부터 찍어 주세요.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.detailSize,
            fontWeight: AppText.detailWeight,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: Semantics(
            image: true,
            label: '$hint 1번 먼 쪽 왼쪽, 2번 먼 쪽 오른쪽, 3번 가까운 쪽 오른쪽, 4번 가까운 쪽 왼쪽',
            child: AspectRatio(
              aspectRatio: 360 / 186,
              child: CustomPaint(painter: _GuidePainter(inner, placed)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(hint, textAlign: TextAlign.center),
        Semantics(
          liveRegion: true,
          child: Text(
            placed < 4
                ? '${placed + 1}번 · ${order[placed]}'
                : '네 점을 드래그해 위치를 조절할 수 있어요.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.detailSize,
              fontWeight: AppText.detailWeight,
              color: Color(0xff123e2c),
            ),
          ),
        ),
      ],
    );
  }
}

class _GuidePainter extends CustomPainter {
  final bool inner;
  final int placed;
  _GuidePainter(this.inner, this.placed);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 186);
    const forest = Color(0xff123e2c);
    const yellow = Color(0xffffdf48);
    const cyan = Color(0xff59f4eb);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 360, 186),
        const Radius.circular(14),
      ),
      Paint()..color = forest,
    );
    Offset project(Offset p) {
      final t = p.dy / 13.4;
      final depth = t / (1.6 - 0.6 * t);
      return Offset(
        180 + (p.dx / 6.1 - 0.5) * (150 + 110 * depth),
        24 + 136 * depth,
      );
    }

    void label(String text, Offset at, Color color, double font) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.subtitleSize,
            fontWeight: AppText.subtitleWeight,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    Path polygon(bool inside) => Path()
      ..addPolygon(
        CourtMap.referencePoints(inside).map(project).toList(),
        true,
      );
    canvas.drawPath(polygon(false), Paint()..color = const Color(0xff20674e));
    final line = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(polygon(false), line);
    void segment(double x, double y, double u, double v) =>
        canvas.drawLine(project(Offset(x, y)), project(Offset(u, v)), line);
    for (final x in [0.46, 5.64]) {
      segment(x, 0, x, 13.4);
    }
    for (final y in [0.76, 4.72, 8.68, 12.64]) {
      segment(0, y, 6.1, y);
    }
    segment(3.05, 0, 3.05, 4.72);
    segment(3.05, 8.68, 3.05, 13.4);
    final selection = polygon(inner);
    canvas.drawPath(selection, Paint()..color = const Color(0x2259f4eb));
    canvas.drawPath(
      selection,
      line
        ..color = cyan
        ..strokeWidth = 2.4,
    );
    line
      ..color = Colors.white
      ..strokeWidth = 1.5;
    for (var i = 0; i < 24; i++) {
      final x = -0.35 + i * 0.29;
      segment(x, 6.7, x + 0.18, 6.7);
    }
    label('네트', Offset(42, project(const Offset(0, 6.7)).dy), cyan, 12);
    label('먼 쪽', const Offset(180, 12), Colors.white, 12);
    label('카메라 · 가까운 쪽', const Offset(180, 173), Colors.white, 12);
    final points = CourtMap.referencePoints(inner).map(project).toList();
    for (var i = 0; i < 4; i++) {
      final p = points[i];
      final badge = p + Offset(i == 0 || i == 3 ? -29 : 29, i < 2 ? -5 : 5);
      final color = i < placed ? cyan : yellow;
      canvas.drawLine(
        p,
        badge,
        line
          ..color = color
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(p, 5, Paint()..color = forest);
      canvas.drawCircle(p, 3.7, Paint()..color = color);
      if (i == placed) canvas.drawCircle(badge, 14, line..color = Colors.white);
      canvas.drawCircle(badge, 11, Paint()..color = color);
      label('${i + 1}', badge, forest, 15);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GuidePainter old) =>
      inner != old.inner || placed != old.placed;
}
