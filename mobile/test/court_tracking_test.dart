import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:rally_mobile/services/court_tracking.dart';

void main() {
  test('projects a trapezoid and rejects crossed corners', () {
    const p = [Offset(.3, .2), Offset(.7, .2), Offset(.9, .8), Offset(.1, .8)];
    final m = CourtMap.fit(p)!;
    expect(
      (m.project(const Offset(.5, .4)) - const Offset(3.05, 6.7)).distance,
      lessThan(1e-6),
    );
    expect(
      (CourtMap.fit(p, inner: true)!.project(p[2]) - const Offset(5.64, 8.68))
          .distance,
      lessThan(1e-6),
    );
    expect(CourtMap.fit([p[0], p[2], p[1], p[3]]), isNull);
  });
  test('doubles keeps ids over one missing sample and filters spectators', () {
    final t = CourtTracker(2);
    t.add(const [
      Offset(1, 3),
      Offset(4, 2),
      Offset(1, 8),
      Offset(4, 9),
      Offset(10, 2),
    ]);
    t.add(const [Offset(4, 9), Offset(4, 2), Offset(1, 8)]);
    t.add(const [Offset(4, 2), Offset(1.3, 3), Offset(4, 9), Offset(1, 8)]);
    expect(t.frames[1].containsKey(1), false);
    expect(t.frames.last[1], const Offset(1.3, 3));
    expect(t.frames.last[4], const Offset(4, 9));
  });
}
