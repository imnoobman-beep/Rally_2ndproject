import '../theme/app_text.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/proximity/ble_service.dart';
import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_controller.dart';

// The feature follows RALLY's existing forest/lime palette.
const proximityForest = Color(0xff123e2c);
const proximityLime = Color(0xffd5f347);
const _mutedOnForest = Color(0xffc8e2d3);

String proximityClock(Duration duration) {
  final seconds = math.max(0, duration.inSeconds);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(seconds ~/ 3600)}:${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
}

String proximityPhaseLabel(ClubActivityPhase phase) => switch (phase) {
  ClubActivityPhase.initializing => '활동 준비 중',
  ClubActivityPhase.idle => '꺼짐',
  ClubActivityPhase.starting => '활동 시작 준비 중',
  ClubActivityPhase.active => '활동 기록 중',
  ClubActivityPhase.paused => '잠시 멈춤',
  ClubActivityPhase.stopping => '활동 종료 처리 중',
  ClubActivityPhase.cleanupRequired => '종료 확인 필요',
};

String? proximityReadinessLabel(ClubBleReadiness readiness) =>
    switch (readiness) {
      ClubBleReadiness.checking => '블루투스 상태 확인 중',
      ClubBleReadiness.ready => null,
      ClubBleReadiness.unsupported =>
        'Android 12 이상 및 BLE 송수신 지원 기기에서 사용할 수 있어요.',
      ClubBleReadiness.permissionRequired => '주변 기기 권한을 허용해 주세요.',
      ClubBleReadiness.permissionBlocked => '주변 기기 권한이 차단되었어요. 앱 설정에서 허용해 주세요.',
      ClubBleReadiness.bluetoothOff => '블루투스가 꺼져 있어요. 기기 설정에서 켜 주세요.',
      ClubBleReadiness.locationServicesOff => '기기의 위치 서비스 설정을 확인해 주세요.',
      ClubBleReadiness.unavailable => '블루투스 상태를 확인할 수 없어요. 다시 확인해 주세요.',
    };

const proximityConsent =
    '켜 두면 함께 운동하기를 켠 RALLY 회원과 동호회에 상관없이 서로를 인식하고, 함께 운동한 시간을 기록해요. '
    '인식한 회원끼리는 서로의 닉네임(없으면 이름)과 급수가 보여요. '
    '직접 끌 때까지 이 계정에 켜진 상태로 남아요. '
    '앱을 벗어나거나 블루투스를 끄면 멈췄다가 돌아오면 이어져요.';

/// 앱 상단의 켜기/끄기. 계정 설정을 이어받으며 화면을 옮겨도 유지됩니다.
class ProximityHeaderButton extends StatefulWidget {
  const ProximityHeaderButton({
    super.key,
    required this.api,
    required this.onOpen,
  });
  final ClubProximityApi api;

  /// 자세한 상태와 기록 화면을 엽니다.
  final VoidCallback onOpen;

  @override
  State<ProximityHeaderButton> createState() => _ProximityHeaderButtonState();
}

class _ProximityHeaderButtonState extends State<ProximityHeaderButton> {
  late final _activity = ClubProximityController.attach(widget.api);
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _activity;
  }

  @override
  void dispose() {
    _activity.detach();
    super.dispose();
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(label: '상태 보기', onPressed: widget.onOpen),
        ),
      );
  }

  Future<void> _toggle() async {
    if (_asking) return;
    _asking = true;
    try {
      if (_activity.enabled || _activity.cleanupPending) {
        await _activity.stop();
        return _say(_activity.error ?? '함께 운동하기를 껐어요.');
      }
      await _activity.refreshReadiness();
      if (!mounted) return;
      if (_activity.readiness == ClubBleReadiness.unsupported) {
        return _say(proximityReadinessLabel(_activity.readiness)!);
      }
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('함께 운동하기를 켤까요?'),
          content: const SingleChildScrollView(child: Text(proximityConsent)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('돌아가기'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('동의하고 켜기'),
            ),
          ],
        ),
      );
      if (agreed != true || !mounted) return;
      await ClubProximityController.enable(widget.api);
      final reason =
          _activity.error ?? proximityReadinessLabel(_activity.readiness);
      _say(
        _activity.active
            ? '함께 운동하기를 켰어요. 직접 끌 때까지 유지돼요.'
            : _activity.enabled
            ? ['함께 운동하기를 켰어요.', ?reason].join(' ')
            : reason ?? '함께 운동하기를 켜지 못했어요. 자세한 상태를 확인해 주세요.',
      );
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _activity,
    builder: (context, _) {
      final on = _activity.enabled;
      final (icon, color, state) = _activity.cleanupPending
          ? (Icons.warning_amber_rounded, _waiting, '종료 확인 필요')
          : !on
          ? (Icons.bluetooth_disabled, null, '꺼짐')
          : !_activity.active
          ? (Icons.bluetooth, _waiting, '켜짐, 잠시 멈춤')
          : _activity.confirmedCount > 0
          ? (Icons.bluetooth_connected, proximityLime, '켜짐, 회원 인식 중')
          : (Icons.bluetooth_searching, proximityLime, '켜짐');
      return Semantics(
        toggled: on,
        child: IconButton(
          tooltip: '함께 운동하기 $state',
          onPressed: _activity.changing ? null : _toggle,
          icon: Icon(icon, color: color),
        ),
      );
    },
  );
}

const _waiting = Color(0xffffca84);

/// 진행 상태를 보여 주고 상태 화면으로 이동합니다. 켜고 끄는 곳은 앱 상단입니다.
class ClubProximityEntry extends StatelessWidget {
  const ClubProximityEntry({
    super.key,
    required this.owner,
    required this.onOpen,
  });

  final ClubProximityController owner;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: owner,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final phase = owner.phase;
    final active = phase == ClubActivityPhase.active;
    final cleanup = phase == ClubActivityPhase.cleanupRequired;
    final theme = Theme.of(context);
    final foreground = Colors.white;
    final indicator = cleanup ? _waiting : proximityLime;
    return Material(
      color: proximityForest,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: indicator.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      cleanup
                          ? Icons.warning_amber_rounded
                          : active
                          ? Icons.bluetooth_searching
                          : Icons.bluetooth,
                      color: indicator,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '함께 운동하기',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontFamily: AppText.family,
                            fontSize: AppText.itemSize,
                            fontWeight: AppText.itemWeight,
                            color: foreground,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          proximityPhaseLabel(phase),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: indicator,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: foreground),
                ],
              ),
              if (active) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: foreground.withValues(alpha: .18)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 18,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _EntryMetric(
                      label: '현재 근접',
                      value: '${owner.confirmedCount}명',
                    ),
                    _EntryMetric(
                      label: '활동 경과',
                      value: proximityClock(owner.elapsed),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryMetric extends StatelessWidget {
  const _EntryMetric({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: _mutedOnForest),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontFamily: AppText.family,
          fontSize: AppText.itemSize,
          fontWeight: AppText.itemWeight,
          color: Colors.white,
        ),
      ),
    ],
  );
}

/// Only visible for the signed-in account and the same backend.
class ClubActivityResumeBanner extends StatelessWidget {
  const ClubActivityResumeBanner({
    super.key,
    required this.transport,
    required this.onOpen,
  });
  final GroupClient transport;
  final ValueChanged<ClubProximityController> onOpen;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ClubProximityController.activityChanges,
    builder: (context, _) {
      final owner = ClubProximityController.ownerForTransport(transport);
      if (owner == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ClubProximityEntry(
          owner: owner,
          onOpen: () {
            final current = ClubProximityController.ownerForTransport(
              transport,
            );
            if (current != null) onOpen(current);
          },
        ),
      );
    },
  );
}

/// A scanning animation, not a map: the rings show device activity and never peer positions.
class ClubProximityRadar extends StatefulWidget {
  const ClubProximityRadar({
    super.key,
    required this.active,
    required this.confirmed,
    required this.checking,
  });
  final bool active, confirmed, checking;
  @override
  State<ClubProximityRadar> createState() => _ClubProximityRadarState();
}

class _ClubProximityRadarState extends State<ClubProximityRadar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  void _updateAnimation() {
    if (widget.active &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled) {
      if (!_animation.isAnimating) _animation.repeat();
    } else {
      _animation.stop();
      _animation.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(covariant ClubProximityRadar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _updateAnimation();
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 224),
        child: AspectRatio(
          aspectRatio: 1,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _RadarPainter(_animation, widget.active),
              child: Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.confirmed && widget.active
                        ? proximityLime
                        : const Color(0xff286448),
                    border: Border.all(
                      color: const Color(0xff8fbfa5).withValues(alpha: .55),
                    ),
                  ),
                  child: Icon(
                    widget.active
                        ? (widget.confirmed
                              ? Icons.people_alt_rounded
                              : Icons.bluetooth_searching)
                        : widget.checking
                        ? Icons.bluetooth_searching
                        : Icons.bluetooth,
                    size: 35,
                    color: widget.active && widget.confirmed
                        ? proximityForest
                        : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.animation, this.active) : super(repaint: animation);
  final Animation<double> animation;
  final bool active;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 5;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xff9bd3b2).withValues(alpha: active ? .34 : .18);
    for (final fraction in [.38, .66, .96]) {
      canvas.drawCircle(center, radius * fraction, ring);
    }
    // Decorative crosshairs and a sweep. No signal-to-distance or direction inference.
    canvas.drawLine(
      center.translate(-radius, 0),
      center.translate(radius, 0),
      ring,
    );
    canvas.drawLine(
      center.translate(0, -radius),
      center.translate(0, radius),
      ring,
    );
    if (!active) return;
    final progress = animation.value;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [
          proximityLime.withValues(alpha: 0),
          proximityLime.withValues(alpha: .30),
          proximityLime.withValues(alpha: 0),
        ],
        stops: const [0, .23, .24],
        transform: GradientRotation(progress * math.pi * 2 - math.pi / 2),
      ).createShader(rect);
    canvas.drawCircle(center, radius, sweep);
    final pulse = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = proximityLime.withValues(alpha: (1 - progress) * .6);
    canvas.drawCircle(center, radius * (.38 + .58 * progress), pulse);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.animation != animation;
}
