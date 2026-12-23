import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/overhead_swing.dart';

List<double> pose(double wristY) => [
  0,
  0,
  for (var index = 0; index < 12; index++) ...[
    50,
    switch (index) {
      2 => 100,
      8 => 30,
      10 => wristY,
      _ => 50,
    },
    [0, 2, 8, 10].contains(index) ? .9 : .1,
  ],
];

void main() {
  test('counts a continuous overhead swing and skips an interrupted track', () {
    final swing = OverheadSwing();
    swing.sample(0, 1, pose(5));
    swing.sample(1, 1, pose(65));
    expect(swing.counts[1], 1);
    swing.sample(3, 1, pose(5));
    swing.sample(5, 1, pose(65));
    expect(swing.counts[1], 1);
  });
}
