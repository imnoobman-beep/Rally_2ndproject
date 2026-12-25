import 'dart:math';

import 'package:material_ui/material_ui.dart';

const _forest = Color(0xff123e2c);
const _lime = Color(0xffd5f347);

/// 콕 쪽에서 똑바로 내려다본 셔틀콕. 연두색 깃털 하나가 위(0도)를 향합니다.
class ShuttleIcon extends StatelessWidget {
  final double size;
  const ShuttleIcon({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/shuttlecock.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

/// 셔틀콕이 올라간 돌림판. [count]칸 가운데 [winner]칸은 밝게 강조합니다.
class ShuttleWheel extends StatelessWidget {
  final int count;
  final int? winner;
  const ShuttleWheel({super.key, required this.count, this.winner});

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WheelPainter(count, winner),
    child: const SizedBox.expand(),
  );
}

class _WheelPainter extends CustomPainter {
  final int count;
  final int? winner;
  const _WheelPainter(this.count, this.winner);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 300);
    const center = Offset.zero;
    const inner = 138.0;
    final face = Rect.fromCircle(center: center, radius: inner);

    canvas.drawCircle(
      const Offset(0, 5),
      142,
      Paint()
        ..color = const Color(0x55071a11)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawCircle(
      center,
      145,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff2f7a5c), Color(0xff0b2a1d)],
        ).createShader(face.inflate(7)),
    );

    final step = 2 * pi / count;
    for (var i = 0; i < count; i++) {
      final colors = i == winner
          ? const [Color(0xff1f7d57), Color(0xff309a6d)]
          : i.isEven
          ? const [Color(0xff2c7a5b), Color(0xff17513a)]
          : const [Color(0xff1c5a42), _forest];
      canvas.drawArc(
        face,
        -pi / 2 - step / 2 + step * i,
        step,
        true,
        Paint()..shader = RadialGradient(colors: colors).createShader(face),
      );
    }
    final line = Paint()
      ..strokeWidth = 2
      ..color = const Color(0x99f7f6f0);
    for (var i = 0; i < count; i++) {
      final angle = -pi / 2 - step / 2 + step * i;
      canvas.drawLine(center, Offset.fromDirection(angle, inner), line);
    }
    canvas.drawCircle(
      center,
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = _lime,
    );
    canvas.drawCircle(
      const Offset(0, 5),
      74,
      Paint()
        ..color = const Color(0x59071a11)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.count != count || old.winner != winner;
}
