import 'dart:io';
import 'dart:typed_data';

import 'package:rally_mobile/services/proximity/club_ble_token.dart';
import 'package:rally_mobile/services/proximity/proximity_tracker.dart';

void main() {
  var checks = 0;
  void check(bool value, String label) {
    if (!value) throw StateError(label);
    checks++;
  }

  const a = '0102030405060708';
  const b = '1020304050607080';
  final encoded = ClubBleToken.encode(a);
  check(encoded.length == 9, '9-byte payload');
  check(
    encoded[0] == 1 && encoded[1] == 1 && encoded[8] == 8,
    'version and token bytes',
  );
  check(ClubBleToken.decode(encoded) == a, 'round trip');
  check(ClubBleToken.decode(ClubBleToken.encode(b)) == b, 'second round trip');
  check(ClubBleToken.decode(null) == null, 'missing payload');
  check(
    ClubBleToken.decode(Uint8List(3)) == null,
    'practice payload not accepted',
  );
  check(
    ClubBleToken.decode(Uint8List.fromList([2, ...encoded.skip(1)])) == null,
    'wrong version',
  );
  check(!ClubBleToken.isValid('user:member'), 'real ID not valid');
  try {
    ClubBleToken.encode('short');
    throw StateError('invalid token accepted');
  } on FormatException {
    checks++;
  }

  var now = DateTime.utc(2026, 12, 23);
  final tracker = ProximityTracker<String>(now: () => now);
  check(tracker.observe(b, -60) == ProximityState.candidate, 'candidate');
  for (final step in [4, 4, 2]) {
    now = now.add(Duration(seconds: step));
    tracker.observe(b, -60);
  }
  check(tracker.confirmedCount == 1, 'confirmed');
  tracker.finishAll();
  check(tracker.sessions.single.participantId == b, 'token identity retained');
  check(tracker.sessions.single.duration.inSeconds == 10, 'duration');
  tracker.finishAll();
  check(tracker.sessions.length == 1, 'no duplicate activity');

  final clockChange = ProximityTracker<String>(now: () => now);
  clockChange.observe(b, -60);
  for (final step in [4, 4, 2]) {
    now = now.add(Duration(seconds: step));
    clockChange.observe(b, -60);
  }
  check(clockChange.confirmedCount == 1, 'confirmed before clock rollback');
  now = now.subtract(const Duration(seconds: 8));
  clockChange.observe(b, -60);
  clockChange.finishAll();
  check(
    clockChange.sessions.single.duration.inSeconds == 10,
    'clock rollback cannot shorten a valid observation',
  );

  final previous = ProximityTracker<int>(now: () => now);
  check(
    previous.observe(102, -60) == ProximityState.candidate,
    '4th-stage int identifier compatibility',
  );
  stdout.writeln('PASS: $checks token codec / generic tracker checks');
}
