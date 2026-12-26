import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/proximity/club_proximity_controller.dart';
import '../theme/app_text.dart';
import 'club_proximity_widgets.dart';

/// 회원을 인식하면 지금 보고 있는 화면 위로 네온 별과 입자가 퍼집니다.
///
/// 화면을 옮기거나 창을 띄우지 않고, 모든 터치와 뒤로 가기는 아래 화면이 그대로 받습니다.
/// 같은 회원을 다시 알리지 않는 일은 [ClubProximityController]가 맡습니다.
class ProximityCelebrationLayer extends StatefulWidget {
  const ProximityCelebrationLayer({super.key, required this.child});
  final Widget child;

  /// 한꺼번에 여러 명이 인식돼도 별은 이만큼만 겹치고, 나머지는 이름표에만 더합니다.
  static const maxBursts = 3;
  static const burstTime = Duration(milliseconds: 2200);
  static const labelTime = Duration(milliseconds: 3200);

  @override
  State<ProximityCelebrationLayer> createState() =>
      _ProximityCelebrationLayerState();
}

typedef _Burst = ({int seed, Alignment center, Duration start});

class _ProximityCelebrationLayerState extends State<ProximityCelebrationLayer>
    with SingleTickerProviderStateMixin {
  static const _centers = [
    Alignment(0, -.28),
    Alignment(-.55, .12),
    Alignment(.55, .3),
  ];

  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier(Duration.zero);
  List<_Burst> _bursts = const [];
  List<ClubProximityConfirmation> _shown = const [];
  String _account = '';
  int _seed = 0;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    ClubProximityController.confirmations.addListener(_onConfirmation);
    ClubProximityController.activityChanges.addListener(_onActivityChanged);
  }

  @override
  void dispose() {
    ClubProximityController.confirmations.removeListener(_onConfirmation);
    ClubProximityController.activityChanges.removeListener(_onActivityChanged);
    _hide?.cancel();
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  void _onConfirmation() {
    final event = ClubProximityController.confirmations.value;
    if (event == null || !mounted) return;
    if (_shown.isEmpty) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
    setState(() {
      _account = AuthService.currentId;
      _shown = [..._shown, event];
      if (!MediaQuery.disableAnimationsOf(context) &&
          _bursts.length < ProximityCelebrationLayer.maxBursts) {
        if (!_ticker.isActive) {
          _time.value = Duration.zero;
          _ticker.start();
        }
        _bursts = [
          ..._bursts,
          (
            seed: _seed,
            center: _centers[_bursts.length % _centers.length],
            start: _time.value,
          ),
        ];
        _seed++;
      }
    });
    _hide?.cancel();
    _hide = Timer(ProximityCelebrationLayer.labelTime, () {
      if (mounted) setState(() => _shown = const []);
    });
  }

  /// 로그아웃한 뒤에는 앞 사용자의 이름을 남기지 않습니다.
  void _onActivityChanged() {
    if (_shown.isEmpty || AuthService.currentId == _account) return;
    _hide?.cancel();
    setState(() => _shown = const []);
  }

  void _tick(Duration elapsed) {
    _time.value = elapsed;
    final live = [
      for (final burst in _bursts)
        if (elapsed - burst.start < ProximityCelebrationLayer.burstTime) burst,
    ];
    if (live.length == _bursts.length) return;
    if (live.isEmpty) _ticker.stop();
    setState(() => _bursts = live);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      widget.child,
      if (_bursts.isNotEmpty)
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(painter: _NeonPainter(_bursts, _time)),
              ),
            ),
          ),
        ),
      if (_shown.isNotEmpty)
        Positioned.fill(
          child: IgnorePointer(
            child: SafeArea(
              child: Align(
                alignment: const Alignment(0, -.92),
                child: _Label(_shown),
              ),
            ),
          ),
        ),
    ],
  );
}

class _Label extends StatelessWidget {
  const _Label(this.events);
  final List<ClubProximityConfirmation> events;

  static String title(List<ClubProximityConfirmation> events) {
    final name = events.first.peer?.name;
    final first = name == null ? 'RALLY 회원' : '$name님';
    return events.length == 1
        ? '$first을 만났어요'
        : '$first 외 ${events.length - 1}명을 만났어요';
  }

  static String? detail(List<ClubProximityConfirmation> events) {
    if (events.length > 1) {
      final names = [
        for (final event in events.skip(1).take(3)) ?event.peer?.name,
      ];
      return names.isEmpty ? null : names.join(', ');
    }
    final peer = events.single.peer;
    if (peer == null) return null;
    return [
      ?peer.level,
      peer.days == 0 ? '처음 함께 운동해요' : '함께 운동한 날 ${peer.days}일',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final detail = _Label.detail(events);
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: proximityForest.withValues(alpha: .94),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: proximityLime, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: proximityLime.withValues(alpha: .45),
                blurRadius: 18,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title(events),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                  color: proximityLime,
                ),
              ),
              if (detail != null)
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.detailSize,
                    fontWeight: AppText.detailWeight,
                    color: Colors.white,
                  ),
                ),
              if (events.any((event) => event.mock))
                const Text(
                  '모의 인식 · 실제 블루투스 아님',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.detailSize,
                    fontWeight: AppText.detailWeight,
                    color: Color(0xffffca84),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NeonPainter extends CustomPainter {
  _NeonPainter(this.bursts, this.time) : super(repaint: time);
  final List<_Burst> bursts;
  final ValueNotifier<Duration> time;

  static const _colors = [
    proximityLime,
    Color(0xff7dffb2),
    Colors.white,
    Color(0xff5ef2ff),
  ];

  static Path _star(Offset center, double radius, double turn) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final angle = turn - math.pi / 2 + i * math.pi / 5;
      final reach = i.isEven ? radius : radius * .46;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * reach;
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    return path..close();
  }

  /// 넓게 번지는 빛, 색이 있는 관, 흰 심지를 차례로 겹쳐 네온처럼 보이게 합니다.
  static void _neon(
    Canvas canvas,
    Path path,
    Color color,
    double width,
    double alpha,
  ) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        path,
        paint
          ..color = color.withValues(alpha: alpha * .55)
          ..strokeWidth = width * 3.2
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 2.4),
      )
      ..drawPath(
        path,
        paint
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = width
          ..maskFilter = null,
      )
      ..drawPath(
        path,
        paint
          ..color = Colors.white.withValues(alpha: alpha * .9)
          ..strokeWidth = width * .35,
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final reach = size.longestSide;
    for (final burst in bursts) {
      final t =
          ((time.value - burst.start).inMicroseconds /
                  ProximityCelebrationLayer.burstTime.inMicroseconds)
              .clamp(0.0, 1.0);
      final center = burst.center.alongSize(size);
      final fade = t < .55 ? 1.0 : 1 - (t - .55) / .45;
      final spread = Curves.easeOutCubic.transform(t);
      canvas.drawCircle(
        center,
        reach * .75 * spread,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = proximityLime.withValues(alpha: .35 * (1 - t)),
      );
      final random = math.Random(burst.seed);
      for (var i = 0; i < 34; i++) {
        final angle = (i + random.nextDouble()) * math.pi * 2 / 34;
        final distance = reach * (.25 + .6 * random.nextDouble()) * spread;
        final color = _colors[random.nextInt(_colors.length)];
        final radius = 3.0 + 6 * random.nextDouble();
        final turn = random.nextDouble() * math.pi + t * 3;
        final twinkle = .65 + .35 * math.sin(t * 22 + i);
        final at = center + Offset(math.cos(angle), math.sin(angle)) * distance;
        final alpha = fade * twinkle;
        if (i % 3 == 0) {
          _neon(canvas, _star(at, radius * 1.8, turn), color, 1.8, alpha);
        } else {
          canvas
            ..drawCircle(
              at,
              radius,
              Paint()..color = color.withValues(alpha: alpha * .22),
            )
            ..drawCircle(
              at,
              radius * .4,
              Paint()..color = color.withValues(alpha: alpha),
            );
        }
      }
      final pop = Curves.elasticOut.transform((t / .4).clamp(0.0, 1.0));
      final star = math.min(size.shortestSide * .2, 96.0) * pop;
      if (star > 0) {
        _neon(
          canvas,
          _star(center, star * (1 + .15 * t), .25 * t),
          proximityLime,
          5,
          fade,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NeonPainter oldDelegate) =>
      oldDelegate.bursts != bursts;
}
