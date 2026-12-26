import '../theme/app_text.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_controller.dart';
import 'club_proximity_widgets.dart';

/// Current-route feedback only; it does not push routes or replay old confirmations.
class ClubProximityFeedback extends StatefulWidget {
  final ClubProximityApi api;
  final Widget child;

  const ClubProximityFeedback({
    super.key,
    required this.api,
    required this.child,
  });

  @override
  State<ClubProximityFeedback> createState() => _ClubProximityFeedbackState();
}

class _ClubProximityFeedbackState extends State<ClubProximityFeedback>
    with WidgetsBindingObserver {
  Timer? _dismissTimer;
  int _newlyConfirmed = 0;
  int _confirmedCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ClubProximityController.confirmations.addListener(_onConfirmation);
    ClubProximityController.activityChanges.addListener(_onActivityChanged);
  }

  void _onConfirmation() {
    final event = ClubProximityController.confirmations.value;
    if (!mounted ||
        event == null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final owner = ClubProximityController.ownerFor(widget.api);
    if (owner == null || owner.phase != ClubActivityPhase.active) return;
    final first = _newlyConfirmed == 0;
    if (first && !owner.claimCelebration()) return;
    setState(() {
      _newlyConfirmed++;
      _confirmedCount = event.confirmedCount;
    });
    // Concurrent confirmations update this panel rather than stacking dialogs.
    if (first) {
      unawaited(HapticFeedback.mediumImpact().catchError((Object _) {}));
      if (!MediaQuery.accessibleNavigationOf(context)) {
        _dismissTimer = Timer(const Duration(milliseconds: 2400), _dismiss);
      }
    }
  }

  void _onActivityChanged() {
    if (_newlyConfirmed > 0 &&
        !ClubProximityController.isActiveFor(widget.api)) {
      _dismiss();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _dismiss();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Never show a stale confirmation on returning to a previously covered route.
    if (ModalRoute.of(context)?.isCurrent != true) _clear();
  }

  @override
  void didUpdateWidget(covariant ClubProximityFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api.clubId != widget.api.clubId ||
        oldWidget.api.transport.baseUrl != widget.api.transport.baseUrl) {
      _clear();
    }
  }

  void _clear() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    _newlyConfirmed = 0;
  }

  void _dismiss() {
    if (mounted && _newlyConfirmed > 0) {
      setState(_clear);
    } else {
      _clear();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ClubProximityController.confirmations.removeListener(_onConfirmation);
    ClubProximityController.activityChanges.removeListener(_onActivityChanged);
    _dismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _newlyConfirmed == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _newlyConfirmed > 0) _dismiss();
    },
    child: Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: _newlyConfirmed > 0,
          child: AbsorbPointer(
            absorbing: _newlyConfirmed > 0,
            child: widget.child,
          ),
        ),
        if (_newlyConfirmed > 0)
          Positioned.fill(
            child: ClubProximitySuccessView(
              newlyConfirmed: _newlyConfirmed,
              confirmedCount: _confirmedCount,
              onDismiss: _dismiss,
            ),
          ),
      ],
    ),
  );
}

/// Full-screen confirmation of local proximity, not a server-saved match.
class ClubProximitySuccessView extends StatelessWidget {
  const ClubProximitySuccessView({
    super.key,
    required this.newlyConfirmed,
    required this.confirmedCount,
    required this.onDismiss,
  });

  final int newlyConfirmed, confirmedCount;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Material(
      color: proximityForest,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: reducedMotion ? 1.0 : 0.0, end: 1.0),
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 800),
                  curve: Curves.easeOutCubic,
                  builder: (context, progress, child) => ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 240),
                      child: AspectRatio(
                        aspectRatio: 1.15,
                        child: CustomPaint(
                          painter: _ConnectionPainter(progress),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              for (final side in [-1.0, 1.0])
                                Align(
                                  alignment: Alignment(
                                    side * (.95 - .2 * progress),
                                    -.08,
                                  ),
                                  child: FractionallySizedBox(
                                    widthFactor: .32,
                                    child: AspectRatio(
                                      aspectRatio: 1,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: const Color(0xff286448),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xff8fbfa5),
                                            width: 2,
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(
                                            Icons.person_rounded,
                                            size: 36,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Align(
                                alignment: const Alignment(0, .62),
                                child: Transform.scale(
                                  scale: .3 + .7 * progress,
                                  child: const CircleAvatar(
                                    radius: 26,
                                    backgroundColor: proximityLime,
                                    foregroundColor: proximityForest,
                                    child: Icon(Icons.check_rounded, size: 34),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      const Text(
                        '근접 인식 성공!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.titleSize,
                          fontWeight: AppText.titleWeight,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '동호회원 $newlyConfirmed명과 근접 확인',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.subtitleSize,
                          fontWeight: AppText.subtitleWeight,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '현재 근접 인식 $confirmedCount명 · 공동 활동 기록은 구간 종료 후 확인',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.detailSize,
                          fontWeight: AppText.detailWeight,
                          color: Color(0xffc8e2d3),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: proximityLime,
                    foregroundColor: proximityForest,
                    minimumSize: const Size(144, 48),
                  ),
                  onPressed: onDismiss,
                  child: const Text('확인'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionPainter extends CustomPainter {
  const _ConnectionPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .46);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xff8fbfa5).withValues(alpha: .35);
    for (final fraction in [.27, .40, .48]) {
      canvas.drawCircle(
        center,
        size.height * fraction * (.5 + .5 * progress),
        ring,
      );
    }
    final line = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = proximityLime.withValues(alpha: progress);
    canvas.drawLine(
      center.translate(-size.width * .24 * progress, 0),
      center.translate(size.width * .24 * progress, 0),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant _ConnectionPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
