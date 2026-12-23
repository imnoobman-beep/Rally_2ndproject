import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_controller.dart';

/// Foreground-only feedback attached to the club detail and activity routes.
/// It never pushes a route or replays a confirmation that occurred off-screen.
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
    if (event == null ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        !ClubProximityController.isActiveFor(widget.api)) {
      return;
    }
    setState(() {
      _newlyConfirmed++;
      _confirmedCount = event.confirmedCount;
    });
    // Concurrent confirmations update this panel instead of stacking dialogs.
    _dismissTimer ??= Timer(const Duration(milliseconds: 2400), _dismiss);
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
  void didUpdateWidget(covariant ClubProximityFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api.clubId != widget.api.clubId ||
        oldWidget.api.transport.baseUrl != widget.api.transport.baseUrl) {
      _dismissTimer?.cancel();
      _dismissTimer = null;
      _newlyConfirmed = 0;
    }
  }

  void _dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    if (mounted && _newlyConfirmed > 0) {
      setState(() => _newlyConfirmed = 0);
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
  Widget build(BuildContext context) => Stack(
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
  );
}

/// One full-screen success state; no claim that a match was saved on the server.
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
    final colors = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final foreground = colors.onPrimary;

    return Material(
      color: colors.primary,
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
                  builder: (context, progress, child) => SizedBox.square(
                    dimension: 192,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final diameter in [188.0, 148.0, 110.0])
                          Transform.scale(
                            scale: .35 + .65 * progress,
                            child: Container(
                              width: diameter,
                              height: diameter,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: foreground.withValues(alpha: .36),
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        Transform.scale(
                          scale: .45 + .55 * progress,
                          child: Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              color: foreground,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              color: colors.primary,
                              size: 58,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      Text(
                        '근접 인식 성공!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '동호회원 $newlyConfirmed명과 근접 확인',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: foreground, fontSize: 18),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '현재 근접 인식 $confirmedCount명 · 공동 기록은 구간 종료 후 확인',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: foreground, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: foreground,
                    foregroundColor: colors.primary,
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
