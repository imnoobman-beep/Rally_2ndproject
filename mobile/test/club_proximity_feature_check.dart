import 'dart:io';

import 'package:rally_mobile/services/proximity/club_proximity_history.dart';
import 'package:rally_mobile/services/proximity/proximity_tracker.dart';

int checked = 0;
void equal(Object? expected, Object? actual) {
  if (expected != actual) throw StateError('Expected $expected, got $actual');
  checked++;
}

void main() {
  final base = DateTime.fromMillisecondsSinceEpoch(1800000000000);
  var now = base;
  final tracker = ProximityTracker<String>(
    now: () => now,
    exitRssi: -76,
    timeout: const Duration(seconds: 8),
  );
  equal(null, tracker.observe('A', -73));
  equal(0, tracker.candidateCount);
  equal(ProximityState.candidate, tracker.observe('A', -69));
  now = base.add(const Duration(seconds: 5));
  tracker.observe('A', -68);
  now = base.add(const Duration(seconds: 11));
  equal(ProximityState.confirmed, tracker.observe('A', -69));
  now = base.add(const Duration(seconds: 18));
  equal(true, tracker.accepts('A', -74));
  tracker.observe('A', -74);
  equal(1, tracker.confirmedCount);
  equal(0, tracker.sessions.length);
  now = base.add(const Duration(seconds: 26));
  equal(null, tracker.observe('A', -74));
  equal(1, tracker.sessions.length);
  equal(18, tracker.sessions.single.duration.inSeconds);
  equal(0, tracker.confirmedCount);
  equal(0, tracker.candidateCount);
  equal(ProximityState.candidate, tracker.observe('A', -68));
  tracker.finishParticipant('A');
  equal(1, tracker.sessions.length);

  final result = summarizeClubActivity(
    [
      const ClubActivityInterval('A', 0, 20),
      const ClubActivityInterval('A', 15, 40),
      const ClubActivityInterval('A', 40, 50),
      const ClubActivityInterval('A', 60, 85),
      const ClubActivityInterval('A', 60, 85),
      const ClubActivityInterval('B', 30, 110),
      const ClubActivityInterval('C', 0, 5),
    ],
    10,
    90,
  );
  equal(2, result.length);
  equal('A', result.first.peer);
  equal(65, result.first.durationMs);
  equal(2, result.first.intervals);
  equal('B', result.last.peer);
  equal(60, result.last.durationMs);
  equal(1, result.last.intervals);
  equal(0, summarizeClubActivity([], 0, 10).length);
  final sameName = summarizeClubActivity(
    [
      const ClubActivityInterval('동명이인', 0, 20, peerKey: 'first'),
      const ClubActivityInterval('동명이인', 0, 30, peerKey: 'second'),
      const ClubActivityInterval('이전 닉네임', 10, 30, peerKey: 'first'),
    ],
    0,
    100,
  );
  equal(2, sameName.length);
  equal(30, sameName.firstWhere((s) => s.peerKey == 'first').durationMs);
  equal(30, sameName.firstWhere((s) => s.peerKey == 'second').durationMs);
  stdout.writeln(
    'PASS: $checked club proximity hysteresis / gap / daily union checks',
  );
}
