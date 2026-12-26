import '../theme/app_text.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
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
  ClubActivityPhase.idle => '활동 시작 전',
  ClubActivityPhase.starting => '활동 시작 준비 중',
  ClubActivityPhase.active => '활동 기록 중',
  ClubActivityPhase.stopping => '활동 종료 처리 중',
  ClubActivityPhase.cleanupRequired => '종료 확인 필요',
};

/// Reactive entry point, without acquiring another controller or starting BLE.
class ClubProximityEntry extends StatelessWidget {
  const ClubProximityEntry({
    super.key,
    required this.api,
    required this.onOpen,
    this.title = '함께 운동하기',
    this.onlyRunning = false,
    this.compact = false,
    this.margin = EdgeInsets.zero,
  });

  final ClubProximityApi api;
  final VoidCallback onOpen;
  final String title;
  final bool onlyRunning, compact;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ClubProximityController.activityChanges,
    builder: (context, _) {
      final owner = ClubProximityController.ownerFor(api);
      if (owner == null) {
        return onlyRunning ? const SizedBox.shrink() : _card(context, null);
      }
      return ListenableBuilder(
        listenable: owner,
        builder: (context, _) {
          final current = ClubProximityController.ownerFor(api);
          return current == null && onlyRunning
              ? const SizedBox.shrink()
              : _card(context, current);
        },
      );
    },
  );

  Widget _card(BuildContext context, ClubProximityController? owner) {
    final phase = owner?.phase ?? ClubActivityPhase.idle;
    final active = phase == ClubActivityPhase.active;
    final cleanup = phase == ClubActivityPhase.cleanupRequired;
    final theme = Theme.of(context);
    final foreground = Colors.white;
    final indicator = cleanup ? const Color(0xffffca84) : proximityLime;
    return Padding(
      padding: margin,
      child: Material(
        color: proximityForest,
        borderRadius: BorderRadius.circular(compact ? 14 : 20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: compact ? 38 : 46,
                      height: compact ? 38 : 46,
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
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFamily: AppText.family,
                              fontSize: AppText.itemSize,
                              fontWeight: AppText.itemWeight,
                              color: foreground,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            phase == ClubActivityPhase.idle
                                ? '주변 동호회원과 활동을 기록하세요'
                                : proximityPhaseLabel(phase),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: phase == ClubActivityPhase.idle
                                  ? _mutedOnForest
                                  : indicator,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: foreground),
                  ],
                ),
                if (active && owner != null) ...[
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
    this.excludeClubIds = const {},
  });
  final GroupClient transport;
  final ValueChanged<ClubProximityController> onOpen;
  final Set<int> excludeClubIds;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ClubProximityController.activityChanges,
    builder: (context, _) {
      final owner = ClubProximityController.ownerForTransport(transport);
      if (owner == null || excludeClubIds.contains(owner.api.clubId)) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ClubProximityEntry(
          api: owner.api,
          onlyRunning: true,
          compact: true,
          title: owner.clubName ?? '진행 중인 함께 운동하기',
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
