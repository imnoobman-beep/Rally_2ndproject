import 'package:flutter/services.dart';

import 'posture.dart';
import 'overhead_swing.dart';
part 'court_flights.dart';
part 'attack_attempts.dart';

const poseChannel = MethodChannel('rally/pose');
const stepMs = 250;

class CourtMap {
  final List<double> h;
  CourtMap._(this.h);

  static List<Offset> referencePoints(bool inner) {
    final a = inner ? 0.46 : 0.0;
    final b = inner ? 4.72 : 0.0;
    return [
      Offset(a, b),
      Offset(6.1 - a, b),
      Offset(6.1 - a, 13.4 - b),
      Offset(a, 13.4 - b),
    ];
  }

  static CourtMap? fit(List<Offset> corners, {bool inner = false}) {
    if (corners.length != 4) return null;
    final world = referencePoints(inner);
    final rows = <List<double>>[];
    for (var i = 0; i < 4; i++) {
      final p = corners[i], q = corners[(i + 1) % 4], r = corners[(i + 2) % 4];
      if ((q - p).dx * (r - q).dy - (q - p).dy * (r - q).dx < 0.001) {
        return null;
      }
      final x = p.dx, y = p.dy, u = world[i].dx, v = world[i].dy;
      rows.add([x, y, 1, 0, 0, 0, -x * u, -y * u, u]);
      rows.add([0, 0, 0, x, y, 1, -x * v, -y * v, v]);
    }
    // Solve the eight projective coefficients with partial pivoting.
    for (var i = 0; i < 8; i++) {
      var pivot = i;
      for (var j = i + 1; j < 8; j++) {
        if (rows[j][i].abs() > rows[pivot][i].abs()) pivot = j;
      }
      final row = rows[pivot];
      rows[pivot] = rows[i];
      rows[i] = row;
      final scale = row[i];
      if (scale.abs() < 1e-10) return null;
      for (var k = i; k < 9; k++) {
        row[k] /= scale;
      }
      for (var j = 0; j < 8; j++) {
        if (i == j) continue;
        final f = rows[j][i];
        for (var k = i; k < 9; k++) {
          rows[j][k] -= f * row[k];
        }
      }
    }
    return CourtMap._(rows.map((r) => r.last).toList());
  }

  Offset project(Offset p) {
    double dot(int i) => h[i] * p.dx + h[i + 1] * p.dy;
    return Offset(dot(0) + h[2], dot(3) + h[5]) / (dot(6) + 1);
  }
}

class ShuttleTrace {
  bool sampled = false;
  bool courtFiltered = false;
  final points = <({int ms, Offset p, bool start})>[];
  void add(List batch) {
    sampled = true;
    for (final row in batch) {
      if (row is! List ||
          row.length != 4 ||
          row[0] is! int ||
          row[1] is! num ||
          row[2] is! num) {
        continue;
      }
      final int ms = row[0];
      final p = Offset((row[1] as num).toDouble(), (row[2] as num).toDouble());
      if (!p.isFinite ||
          p.dx < 0 ||
          p.dx > 1 ||
          p.dy < 0 ||
          p.dy > 1 ||
          ms < 0 ||
          points.isNotEmpty && ms <= points.last.ms) {
        continue;
      }
      points.add((
        ms: ms,
        p: p,
        start: points.isEmpty || row[3] == 1 || ms - points.last.ms > 100,
      ));
    }
  }

  List<List<num>> encode() => [
    for (final d in points) [d.ms, d.p.dx, d.p.dy, d.start ? 1 : 0],
  ];
  List<Offset> trail(int ms) {
    var lo = 0, hi = points.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (points[mid].ms <= ms) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo == 0 || ms - points[lo - 1].ms > 90) return [];
    final out = <Offset>[];
    for (int j = lo - 1; j >= 0 && ms - points[j].ms <= 300; j--) {
      out.add(points[j].p);
      if (points[j].start) break;
    }
    return out;
  }
}

class CourtTracker {
  final int perSide;
  final bool nearOnly;
  CourtTracker(this.perSide, {this.nearOnly = false});
  int get playerCount => nearOnly ? perSide : perSide * 2;
  final breaks = <int>{};
  final frames = <Map<int, Offset>>[];
  final shuttle = ShuttleTrace();
  final poses = <int, Map<int, List<double?>>>{};

  int? _me;
  Future<void> Function(int?)? persistPlayer;
  int get firstNear => nearOnly ? 1 : perSide + 1;
  bool selectable(int id) =>
      id >= firstNear &&
      id <= playerCount &&
      frames.any((frame) => frame.containsKey(id));
  int? get myPlayer =>
      perSide == 1 ? (selectable(firstNear) ? firstNear : null) : _me;
  void restorePlayer(int? id) {
    _me = id != null && selectable(id) ? id : null;
  }

  Future<void> choosePlayer(int? id) async {
    if (perSide != 2 || (id != null && !selectable(id))) {
      throw ArgumentError.value(id);
    }
    await persistPlayer?.call(id);
    _me = id;
  }

  final attackAttempts = <int, List<AttackAttempt>>{};
  final _attackPoses = <int, List<_AttackPose>>{};
  final overheadSwing = OverheadSwing();

  void addSample(List people, CourtMap map) {
    final samples = Map<Offset, List>.identity();
    for (final p in people) {
      samples[map.project(Offset(p[0], p[1]))] = p;
    }
    add(samples.keys.toList());
    for (final e in frames.last.entries) {
      final row = samples[e.value]!;
      if (row.length == 41) {
        _recordAttackPose(e.key, row);
      }
      overheadSwing.sample(
        frames.length - 1,
        e.key,
        row.length == 41 ? row.sublist(0, 38) : row,
      );
      if (row.length != 26 && row.length != 38 && row.length != 41) continue;
      final values = Posture.measure(
        row.length == 26 ? row : row.sublist(0, 26),
      );
      if (values.any((v) => v != null)) {
        (poses[frames.length - 1] ??= {})[e.key] = values;
      }
    }
  }

  final _last = <int, int>{};
  final _velocity = <int, Offset>{};

  void add(List<Offset> feet) {
    final now = frames.length;
    final current = <int, Offset>{};
    for (var side = nearOnly ? 1 : 0; side < 2; side++) {
      final points = feet
          .where(
            (p) =>
                p.isFinite &&
                p.dx >= -0.75 &&
                p.dx <= 6.85 &&
                p.dy >= -1 &&
                p.dy <= 14.4 &&
                (p.dy < 6.7 ? 0 : 1) == side,
          )
          .toList();
      final center = Offset(3.05, side == 0 ? 3.35 : 10.05);
      points.sort(
        (a, b) => (a - center).distance.compareTo((b - center).distance),
      );
      if (points.length > 8) points.length = 8;
      points.sort((a, b) => a.dx.compareTo(b.dx));
      var best = double.infinity;
      var chosen = <int, Offset>{};
      final used = <int>{};
      final trial = <int, Offset>{};
      void match(int slot, double cost) {
        if (cost >= best) return;
        if (slot == perSide) {
          best = cost;
          chosen = Map.of(trial);
          return;
        }
        final id = (nearOnly ? 0 : side * perSide) + slot + 1;
        final last = _last[id];
        final gap = last == null ? 999 : now - last;
        final previous = last == null ? center : frames[last][id]!;
        final prediction =
            previous + (_velocity[id] ?? Offset.zero) * (gap <= 2 ? 1.0 : 0.0);
        for (var j = 0; j < points.length; j++) {
          if (used.contains(j)) continue;
          final p = points[j];
          if (gap <= 4 && (p - previous).distance > 0.75 + 2.0 * gap) continue;
          final score = gap > 4
              ? 3.0 + (p - center).distance * 0.15
              : (p - prediction).distance;
          trial[id] = p;
          used.add(j);
          match(slot + 1, cost + score);
          trial.remove(id);
          used.remove(j);
        }
        match(slot + 1, cost + 6);
      }

      match(0, 0);
      current.addAll(chosen);
    }
    current.forEach((id, p) {
      final last = _last[id];
      _velocity[id] = last == now - 1
          ? (p - frames[last!][id]!) * 0.65
          : Offset.zero;
      _last[id] = now;
    });
    frames.add(current);
  }
}

Future<CourtTracker> trackVideo(
  String path,
  int duration,
  CourtMap map,
  int perSide,
  bool Function() cancelled,
  void Function(double) progress,
) async {
  final result = CourtTracker(perSide, nearOnly: true);
  final flights = CourtFlights();
  try {
    for (int ms = 0; ms < duration; ms += stepMs) {
      if (cancelled()) break;
      final data = await poseChannel.invokeMapMethod<String, dynamic>(
        'sample',
        {
          'path': path,
          'ms': ms,
          if (ms + stepMs < duration) 'nextMs': ms + stepMs,
        },
      );
      if (cancelled()) break;
      result.addSample(data!['feet'] as List, map);
      if (data['shuttle'] case final List batch) flights.add(batch);
      progress(((ms + stepMs) / duration).clamp(0.0, 1.0));
    }
  } finally {
    await poseChannel.invokeMethod('release', {'path': path, 'ms': 0});
  }
  if (!cancelled()) {
    flights.select(result, map);
    result._findAttacks(map);
  }
  return result;
}
