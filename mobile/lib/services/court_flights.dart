part of 'court_tracking.dart';

typedef _Point = ({int ms, Offset p, bool start});

extension on CourtMap {
  // Solve H * image = floor. Never project a flying shuttle onto the floor.
  Offset screen(double x, double y) {
    final a = h[0] - x * h[6], b = h[1] - x * h[7], c = x - h[2];
    final d = h[3] - y * h[6], e = h[4] - y * h[7], f = y - h[5];
    return Offset(c * e - b * f, a * f - c * d) / (a * e - b * d);
  }
}

class CourtFlights {
  final _tracks = <int, ShuttleTrace>{};
  bool _sampled = false;
  void add(List batch) {
    _sampled = true;
    for (final row in batch) {
      if (row is! List || row.length != 5 || row[4] is! int) continue;
      (_tracks[row[4]] ??= ShuttleTrace()).add([row.sublist(0, 4)]);
    }
  }

  // A vertical screen column above a valid court location may contain a high clear.
  // Bound the near extent by the tracked players to avoid offscreen rear corners.
  bool _supported(List<_Point> track, CourtTracker t, CourtMap map) {
    if (track.length < 4 || t.frames.isEmpty) return false;
    final mid = map.screen(3.05, 6.7);
    final left = map.screen(0, 6.7), right = map.screen(6.1, 6.7);
    final width = right.dx - left.dx;
    if (!mid.isFinite || !width.isFinite || width < .03) return false;
    // The projection of a high flight may lie above the net or far baseline,
    // especially for cameras placed at a diagonal to the court.
    final farL = map.screen(.35, 0), farR = map.screen(5.75, 0);
    int corridor = 0;
    int supported = 0;
    bool linked = false;
    for (final (i, d) in track.indexed) {
      final index = (d.ms / stepMs).round().clamp(0, t.frames.length - 1);
      final players = t.frames[index].values.where(
        (p) =>
            p.isFinite &&
            p.dx >= 0 &&
            p.dx <= 6.1 &&
            p.dy >= 6.7 &&
            p.dy <= 13.4,
      );
      if (players.isEmpty) continue;
      final depth =
          (players.map((p) => p.dy).reduce((a, b) => a > b ? a : b) + 1).clamp(
            6.7,
            13.4,
          );
      bool inside = false;
      for (int k = 0; k <= 12; k++) {
        final y = depth * k / 12;
        final l = map.screen(0, y), r = map.screen(6.1, y);
        if (!l.isFinite || !r.isFinite || r.dx <= l.dx) continue;
        final u = (d.p.dx - l.dx) / (r.dx - l.dx);
        if (u >= -.04 &&
            u <= 1.04 &&
            d.p.dy <= l.dy + (r.dy - l.dy) * u + .025) {
          inside = true;
          break;
        }
      }
      if (!inside) continue;
      supported++;
      final withinLane = players.any((player) {
        final foot = map.screen(player.dx, player.dy);
        if (!foot.isFinite ||
            !farL.isFinite ||
            !farR.isFinite ||
            d.p.dy > foot.dy + .025) {
          return false;
        }
        final low = foot.dx < farL.dx ? foot.dx : farL.dx;
        final high = foot.dx > farR.dx ? foot.dx : farR.dx;
        return d.p.dx >= low - width * .12 && d.p.dx <= high + width * .12;
      });
      if (withinLane) corridor++;
      if (linked) continue;
      // Check the observed path or its short directional extension near either end.
      final edge = i == 0 || i == track.length - 1;
      double reach = 0;
      if (edge) {
        final other = track[i == 0 ? 2 : i - 2];
        final dt = (d.ms - other.ms).abs();
        if (dt > 0) {
          reach = ((d.p.dx - other.p.dx) * 150 / dt).clamp(
            -width * .28,
            width * .28,
          );
        }
      }
      for (final player in players) {
        final foot = map.screen(player.dx, player.dy);
        if (!foot.isFinite || d.p.dy > foot.dy + .045) continue;
        final dx = foot.dx - d.p.dx;
        final near = dx.abs() <= width * .21;
        final along = dx * reach > 0 && dx.abs() <= reach.abs() + width * .16;
        if (near || along) {
          linked = true;
          break;
        }
      }
    }
    return supported >= track.length * .8 &&
        (linked || corridor >= track.length * .8);
  }

  void select(CourtTracker tracker, CourtMap map) {
    if (!_sampled) return;
    final out = tracker.shuttle;
    out.sampled = true;
    out.courtFiltered = true;
    final accepted =
        _tracks.values
            .map((s) => s.points)
            .where((p) => _supported(p, tracker, map))
            .toList()
          ..sort((a, b) => a.first.ms.compareTo(b.first.ms));
    // If multiple court-supported flights overlap, neither is reliable.
    int end = -1;
    for (final (i, track) in accepted.indexed) {
      final ambiguous =
          track.first.ms <= end ||
          (i + 1 < accepted.length &&
              accepted[i + 1].first.ms <= track.last.ms);
      if (track.last.ms > end) end = track.last.ms;
      if (!ambiguous) out.points.addAll(track);
    }
  }
}
