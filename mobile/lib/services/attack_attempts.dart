part of 'court_tracking.dart';

typedef AttackAttempt = ({int ms, double distance, double speed});
typedef _AttackPose = ({
  int ms,
  int arm,
  Offset wrist,
  Offset shoulder,
  double reach,
});

extension _AttackAnalysis on CourtTracker {
  void _recordAttackPose(int player, List row) {
    Offset? joint(int i) {
      final k = 2 + i * 3;
      if ((row[k + 2] as num) < .6) return null;
      final x = ((row[k] as num) - row[38]) / (row[40] - 2 * row[38]);
      final y = ((row[k + 1] as num) - row[39]) / (row[40] - 2 * row[39]);
      final p = Offset(x, y);
      return p.isFinite ? p : null;
    }

    for (var arm = 0; arm < 2; arm++) {
      final shoulder = joint(arm), hip = joint(arm + 2);
      final elbow = joint(arm + 8), wrist = joint(arm + 10);
      if (shoulder == null || hip == null || elbow == null || wrist == null) {
        continue;
      }
      final reach = (shoulder - hip).distance;
      if (reach < .025) continue;
      _attackPoses.putIfAbsent(player, () => []).add((
        ms: (frames.length - 1) * stepMs,
        arm: arm,
        wrist: wrist,
        shoulder: shoulder,
        reach: reach,
      ));
    }
  }

  void _findAttacks(CourtMap map) {
    if (!shuttle.courtFiltered || shuttle.points.length < 3) return;
    final points = shuttle.points;
    final viable = _attackPoses.entries.where((e) => e.value.length >= 4);
    final posesByTime = <int, List<({int player, _AttackPose pose})>>{};
    for (final e in viable) {
      attackAttempts[e.key] = [];
      final armLast = <int, _AttackPose>{};
      for (final pose in e.value) {
        final prev = armLast[pose.arm];
        armLast[pose.arm] = pose;
        if (prev == null || pose.ms - prev.ms != stepMs) continue;
        final motion =
            (pose.wrist - pose.shoulder) - (prev.wrist - prev.shoulder);
        if (motion.distance < pose.reach * .45) continue;
        if (pose.wrist.dy > pose.shoulder.dy + .4 * pose.reach &&
            prev.wrist.dy > prev.shoulder.dy + .4 * prev.reach) {
          continue;
        }
        posesByTime.putIfAbsent(pose.ms, () => []).add((
          player: e.key,
          pose: pose,
        ));
      }
    }
    var last = -1000;
    for (var i = 0; i + 2 < points.length; i++) {
      final a = points[i], b = points[i + 1], c = points[i + 2];
      if (!a.start || b.start || c.start || a.ms - last < 500) continue;
      final delta = c.p - a.p;
      final speed = delta.distance * 1000 / (c.ms - a.ms);
      if (speed < .45) continue;
      final tick = (a.ms / stepMs).round() * stepMs;
      final matches = <int, double>{};
      for (final time in [tick, tick + stepMs]) {
        if ((a.ms - time).abs() > 180) continue;
        for (final e in posesByTime[time] ?? []) {
          final pose = e.pose;
          final prev = time ~/ stepMs;
          final player = frames[prev][e.player];
          if (player == null) continue;
          final from = map.screen(player.dx, player.dy);
          final to = map.screen(player.dx, player.dy < 6.7 ? 13.4 : 0);
          final forward = to - from;
          if (!forward.isFinite ||
              delta.dx * forward.dx + delta.dy * forward.dy <= 0) {
            continue;
          }
          final distance = (a.p - pose.wrist).distance / pose.reach;
          if (distance > 1.25) continue;
          final old = matches[e.player];
          if (old == null || distance < old) matches[e.player] = distance;
        }
      }
      if (matches.length != 1) continue;
      final match = matches.entries.single;
      attackAttempts.putIfAbsent(match.key, () => []).add((
        ms: a.ms,
        distance: match.value,
        speed: speed,
      ));
      last = a.ms;
    }
    _attackPoses.clear();
  }
}
