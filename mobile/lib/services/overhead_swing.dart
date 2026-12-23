import 'dart:ui';

/// Detects an overhead extension followed by a rapid lowering of the same arm.
class OverheadSwing {
  final counts = <int, int>{};
  final _raised = <(int, int), int>{};
  final _last = <int, int>{};

  void sample(int frame, int id, List row) {
    if (row.length != 38) return;
    Offset? joint(int index) {
      final start = 2 + 3 * index;
      final x = row[start] as num, y = row[start + 1] as num;
      final confidence = row[start + 2] as num;
      if (!x.isFinite || !y.isFinite || !(confidence >= .6)) return null;
      return Offset(x.toDouble(), y.toDouble());
    }

    if (_last[id] != frame - 1) {
      _raised.remove((id, 0));
      _raised.remove((id, 1));
    }
    _last[id] = frame;
    var candidate = false;
    for (var arm = 0; arm < 2; arm++) {
      final key = (id, arm);
      final shoulder = joint(arm), hip = joint(2 + arm);
      final elbow = joint(8 + arm), wrist = joint(10 + arm);
      if (shoulder == null || hip == null || elbow == null || wrist == null) {
        _raised.remove(key);
        continue;
      }
      final torso = (shoulder - hip).distance;
      if (torso < 10) {
        _raised.remove(key);
        continue;
      }
      counts.putIfAbsent(id, () => 0);
      if (shoulder.dy - wrist.dy >= .55 * torso &&
          elbow.dy < shoulder.dy &&
          (wrist - shoulder).distance >= .8 * torso) {
        _raised[key] = frame;
      } else if (wrist.dy >= shoulder.dy + .15 * torso) {
        final raised = _raised.remove(key);
        candidate |= raised != null && frame - raised <= 2;
      }
    }
    if (candidate) {
      final last = _lastCandidate[id];
      if (last == null || frame - last >= 4) {
        counts.update(id, (count) => count + 1, ifAbsent: () => 1);
        _lastCandidate[id] = frame;
      }
    }
  }

  final _lastCandidate = <int, int>{};
}
