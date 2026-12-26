import '../theme/app_text.dart';

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';

import '../widgets/shuttle_icon.dart';

const _forest = RallyDesign.green;
const _sand = RallyDesign.surface;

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
          style: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.subtitleSize,
            fontWeight: AppText.subtitleWeight,
            color: _forest,
          ),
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
                child: SizedBox.square(
                  dimension: 300,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: ShuttleWheel(count: _count, winner: _server),
                      ),
                      for (int i = 0; i < _count; i++)
                        Transform.translate(
                          offset: Offset.fromDirection(
                            2 * pi * i / _count - pi / 2,
                            108,
                          ),
                          child: SizedBox(
                            width: 56,
                            child: Text(
                              _name(i),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AppText.family,
                                fontSize: AppText.subtitleSize,
                                fontWeight: AppText.subtitleWeight,
                                color: i == _server
                                    ? const Color(0xffeaff7a)
                                    : Colors.white,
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
                            angle: 2 * pi * (_start + (_end - _start) * value),
                            child: child,
                          );
                        },
                        child: const ShuttleIcon(size: 162),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (_teams.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _sand,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      _team('A팀', _teams.take(_count ~/ 2)),
                      const Text(
                        'VS',
                        style: TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.subtitleSize,
                          fontWeight: AppText.subtitleWeight,
                          color: _forest,
                        ),
                      ),
                      _team('B팀', _teams.skip(_count ~/ 2)),
                    ],
                  ),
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
                      fontFamily: AppText.family,
                      fontSize: AppText.itemSize,
                      fontWeight: AppText.itemWeight,
                      color: _forest,
                    ),
                  ),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _forest,
                  minimumSize: const Size(0, 52),
                ),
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
