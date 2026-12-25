import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';

import '../widgets/shuttle_icon.dart';

const _forest = Color(0xff123e2c);
const _lime = Color(0xffd5f347);

class ShuttleDraw extends StatefulWidget {
  const ShuttleDraw({super.key});

  @override
  State<ShuttleDraw> createState() => _ShuttleDrawState();
}

class _ShuttleDrawState extends State<ShuttleDraw>
    with SingleTickerProviderStateMixin {
  final _random = Random();
  final _fields = List.generate(4, (_) => TextEditingController());
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  int _count = 4;
  List<int> _teams = [];
  int? _server;
  bool _busy = false;
  double _start = 0;
  double _end = 0;

  String _name(int i) {
    final name = _fields[i].text.trim();
    return name.isEmpty ? '선수 ${i + 1}' : name;
  }

  void _clear() {
    _teams = [];
    _server = null;
    _start = _end = 0;
  }

  @override
  void dispose() {
    _spin.dispose();
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _draw({bool serveOnly = false}) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (List.generate(_count, _name).toSet().length != _count) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('선수 이름을 서로 다르게 입력해 주세요.')));
      return;
    }
    final order = List.generate(_count, (i) => i)..shuffle(_random);
    final winner = _random.nextInt(_count);
    setState(() {
      _busy = true;
      _server = null;
      if (!serveOnly) _teams = [];
      _start = _end % 1;
      _end = 5 + winner / _count;
    });
    try {
      await _spin.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!serveOnly) _teams = order;
      _server = winner;
    });
  }

  Widget _team(String team, Iterable<int> members) => Expanded(
    child: Column(
      children: [
        Text(
          team,
          style: const TextStyle(color: _forest, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(members.map(_name).join(' · '), textAlign: TextAlign.center),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('셔틀콕 돌림판')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 2, label: Text('단식')),
                  ButtonSegment(value: 4, label: Text('복식')),
                ],
                selected: {_count},
                onSelectionChanged: _busy
                    ? null
                    : (choice) => setState(() {
                        _count = choice.single;
                        _clear();
                      }),
              ),
              const SizedBox(height: 16),
              for (int row = 0; row < _count; row += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      for (int i = row; i < row + 2; i++) ...[
                        if (i != row) const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _fields[i],
                            enabled: !_busy,
                            maxLength: 12,
                            decoration: InputDecoration(
                              hintText: '선수 ${i + 1}',
                              counterText: '',
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(_clear),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: _CourtWheel(_count)),
                        ),
                        for (int i = 0; i < _count; i++)
                          Align(
                            alignment: Alignment(
                              .96 * sin(2 * pi * i / _count),
                              -.85 * cos(2 * pi * i / _count),
                            ),
                            child: SizedBox(
                              width: 64,
                              child: Text(
                                _name(i),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        AnimatedBuilder(
                          animation: _spin,
                          builder: (_, child) {
                            final value = Curves.easeOutCubic.transform(
                              _spin.value,
                            );
                            return Transform.rotate(
                              angle:
                                  2 * pi * (_start + (_end - _start) * value),
                              child: child,
                            );
                          },
                          child: FractionallySizedBox(
                            widthFactor: .57,
                            heightFactor: .57,
                            child: const FittedBox(
                              child: ShuttleIcon(size: 172),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (_teams.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _team('A팀', _teams.take(_count ~/ 2)),
                    const Text('VS'),
                    _team('B팀', _teams.skip(_count ~/ 2)),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _busy
                        ? '추첨 중…'
                        : _server == null
                        ? '연두색 깃털이 가리키는 선수가 먼저 서브해요'
                        : '첫 서브  ·  ${_name(_server!)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: RallyDesign.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              FilledButton(
                onPressed: _busy ? null : () => _draw(),
                child: Text(_teams.isEmpty ? '팀과 첫 서브 뽑기' : '다시 돌리기'),
              ),
              if (_teams.isNotEmpty)
                TextButton(
                  onPressed: _busy ? null : () => _draw(serveOnly: true),
                  child: const Text('첫 서브만 다시 뽑기'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CourtWheel extends CustomPainter {
  final int count;
  const _CourtWheel(this.count);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero) - const Offset(0, 3);
    final radius = size.shortestSide / 2 - 11;
    final platter = Rect.fromCircle(center: center, radius: radius);
    final metal = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xffe0e8dd),
        Color(0xff687f73),
        Color(0xff1c352c),
        Color(0xff849d8d),
      ],
      stops: [0, .23, .67, 1],
    );
    canvas.drawCircle(
      center.translate(0, 7),
      radius,
      Paint()..color = const Color(0xff081710),
    );
    canvas.drawCircle(
      center.translate(0, 8),
      radius,
      Paint()
        ..color = const Color(0xba070e0b)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = metal.createShader(platter),
    );
    canvas.drawCircle(
      center,
      radius - 5,
      Paint()..color = const Color(0xff102820),
    );
    final face = platter.deflate(18);
    final step = 2 * pi / count;
    for (int i = 0; i < count; i++) {
      final angle = -pi / 2 - step / 2 + step * i;
      final ramp = RadialGradient(
        center: const Alignment(-.32, -.62),
        radius: 1.02,
        colors: i.isEven
            ? const [Color(0xff4c836a), Color(0xff17372c), Color(0xff0d2019)]
            : const [Color(0xff39705a), Color(0xff234c3d), Color(0xff112e24)],
      );
      canvas.drawArc(
        face,
        angle,
        step,
        true,
        Paint()..shader = ramp.createShader(face),
      );
      canvas.drawLine(
        center,
        center + Offset.fromDirection(angle, face.width / 2),
        Paint()
          ..color = const Color(0x999bc7ad)
          ..strokeWidth = 1.2,
      );
    }
    canvas.drawOval(
      face,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff538474),
    );
    final lampGlow = Paint()
      ..color = const Color(0x98d5f347)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    final lamp = Paint()..color = _lime;
    for (int i = 0; i < 24; i++) {
      final p = center + Offset.fromDirection(2 * pi * i / 24, radius - 11);
      canvas.drawCircle(p, 3.6, lampGlow);
      canvas.drawCircle(p, 1.8, lamp);
    }
    canvas.drawCircle(
      center,
      radius * .27,
      Paint()
        ..color = const Color(0x99060e08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(_CourtWheel oldDelegate) => oldDelegate.count != count;
}
