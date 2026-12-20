import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/services/court_tracking.dart';
import 'package:rally_mobile/services/player_report.dart';
import 'package:rally_mobile/services/movement_coach.dart';

void main() {
  test(
    'return timing and transitions reset across breaks and missing samples',
    () {
      final t = CourtTracker(1, nearOnly: true);
      for (final y in [
        10.05,
        8.0,
        8.0,
        10.05,
        12.1,
        12.1,
        10.05,
        8.0,
        8.0,
        null,
        10.05,
      ]) {
        t.frames.add({if (y != null) 1: Offset(3.05, y)});
      }
      t.breaks.add(7);
      final m = MovementCoach(t, PlayerReport(t, 1));
      expect(m.switches, 1);
      expect(m.returns, 2);
      expect(m.medianSeconds, .5);
      expect(m.spacing, isNull);
      t.breaks.add(3);
      expect(MovementCoach(t, PlayerReport(t, 1)).returns, 1);
    },
  );
  test('pair by side with joint coverage gate', () {
    final t = CourtTracker(2);
    for (int i = 0; i < 24; i++) {
      t.frames.add({
        1: const Offset(1, 3),
        2: const Offset(5, 3),
        3: const Offset(1, 8),
        4: const Offset(2, 8),
      });
    }
    final m = MovementCoach(t, PlayerReport(t, 3));
    expect(m.spacing, 1);
    expect(m.closePercent, 100);
    expect(m.cue, contains('1.5m'));
    for (final f in t.frames.take(8)) {
      f.remove(4);
    }
    expect(MovementCoach(t, PlayerReport(t, 3)).pairReliable, isFalse);
  });
  final file = Platform.environment['RALLY_CHECK'];
  if (file != null) {
    test('device positions', () {
      final t = CourtTracker(2, nearOnly: true);
      for (final f in jsonDecode(File(file).readAsStringSync())) {
        t.frames.add({for (final p in f) p[0] as int: Offset(p[1], p[2])});
      }
      for (int id = 1; id <= 2; id++) {
        final m = MovementCoach(t, PlayerReport(t, id));
        debugPrint(
          'COACH P$id ${m.switches} ${m.returns} ${m.spacing} ${m.pairReliable} ${m.cue}',
        );
        expect(m.spacing, isPositive);
      }
    });
  }
}
