import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/court_tracking.dart';

void main() {
  final map = CourtMap.fit(const [
    Offset(.35, .5),
    Offset(.65, .5),
    Offset(.8, .95),
    Offset(.2, .95),
  ])!;
  List<List<num>> line(int id, double x) => [
    for (int k = 0; k < 6; k++)
      [k * 33, x + k * .005, .25 - k * .02, k == 0 ? 1 : 0, id],
  ];
  CourtTracker run(List batch, {bool player = true}) {
    final t = CourtTracker(1, nearOnly: true);
    for (int i = 0; i < 3; i++) {
      t.frames.add({if (player) 1: const Offset(3.05, 10)});
    }
    (CourtFlights()..add(batch)).select(t, map);
    return t;
  }

  test(
    'high flight above the floor survives a simultaneous adjacent flight',
    () {
      final t = run([...line(2, .88), ...line(3, .48), ...line(1, .04)]);
      expect(t.shuttle.points, hasLength(6));
      expect(t.shuttle.points.first.p.dx, .48);
      expect(t.shuttle.courtFiltered, isTrue);
    },
  );
  test('unassociated, ambiguous or unobserved flights never pass', () {
    expect(run(line(1, .04)).shuttle.points, isEmpty);
    expect(run(line(1, .48), player: false).shuttle.points, isEmpty);
    expect(run([...line(1, .44), ...line(2, .54)]).shuttle.points, isEmpty);
  });
  final fixture = Platform.environment['COURT_FIXTURE'];
  if (fixture != null) {
    test('replay calibrated clips', () {
      final result = [];
      for (final row in jsonDecode(File(fixture).readAsStringSync())) {
        final t = CourtTracker(2, nearOnly: true);
        for (final people in row[2]) {
          t.add([for (final p in people) Offset(p[0], p[1])]);
        }
        final court = CourtMap.fit([
          for (final p in row[1]) Offset(p[0], p[1]),
        ])!;
        (CourtFlights()..add(row[3])).select(t, court);
        if ((row[3] as List).isNotEmpty) expect(t.shuttle.sampled, isTrue);
        result.add(t.shuttle.encode());
      }
      expect(result, hasLength(24));
      expect(result.expand((e) => e as List), isNotEmpty);
      File('$fixture.out').writeAsStringSync(jsonEncode(result));
    });
  }
}
