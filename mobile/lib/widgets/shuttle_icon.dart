import 'dart:math';

import 'package:material_ui/material_ui.dart';

class ShuttleIcon extends StatelessWidget {
  final double size;
  const ShuttleIcon({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: const _ShuttlePainter()),
  );
}

class _ShuttlePainter extends CustomPainter {
  const _ShuttlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 200);
    const center = Offset.zero;
    final shadow = Paint()..color = const Color(0x4410241b);
    canvas.drawCircle(center, 93, shadow);
    final feather = Path()
      ..moveTo(-4, -41)
      ..lineTo(-16, -79)
      ..quadraticBezierTo(-16, -92, -1, -94)
      ..quadraticBezierTo(15, -93, 16, -81)
      ..lineTo(4, -41)
      ..close();
    final shaft = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;
    final line = Paint()
      ..strokeWidth = 1
      ..color = const Color(0x5a587066);
    const bounds = Rect.fromLTRB(-16, -94, 16, -40);
    for (int i = 0; i < 16; i++) {
      canvas.save();
      canvas.rotate(i * pi / 8);
      final selected = i == 0;
      final colors = selected
          ? const [Color(0xffa5c922), Color(0xfff3ff80), Color(0xffbfef25)]
          : const [Color(0xffafc2bd), Color(0xffffffff), Color(0xffdde5de)];
      if (selected) canvas.scale(1, 1.055);
      canvas.drawPath(
        feather,
        Paint()..shader = LinearGradient(colors: colors).createShader(bounds),
      );
      canvas.drawLine(
        const Offset(0, -19),
        const Offset(0, -88),
        shaft
          ..color = selected
              ? const Color(0xffd5f347)
              : const Color(0xfff8faf2),
      );
      canvas.drawLine(const Offset(0, -45), const Offset(0, -91), line);
      for (double y = 58; y < 84; y += 6) {
        final span = (y - 40) * .31;
        canvas.drawLine(Offset(0, -y), Offset(span, -y - 7), line);
        canvas.drawLine(Offset(0, -y), Offset(-span, -y - 7), line);
      }
      canvas.restore();
    }
    for (final radius in [31.0, 40.0]) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xffe6ede3),
      );
    }
    canvas.drawCircle(const Offset(2, 4), 25, shadow);
    canvas.drawCircle(
      center,
      24,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.38, -.42),
          radius: .79,
          colors: [Colors.white, Color(0xffefeadd), Color(0xff9d9e93)],
          stops: [0, .6, 1],
        ).createShader(const Rect.fromLTWH(-24, -24, 48, 48)),
    );
  }

  @override
  bool shouldRepaint(_ShuttlePainter oldDelegate) => false;
}
