import 'package:flutter_test/flutter_test.dart';
import 'package:rally_mobile/services/proximity/proximity_session.dart';
import 'package:rally_mobile/services/proximity/proximity_tracker.dart';

void main() {
  late DateTime now;
  late ProximityTracker<int> tracker;

  void advance(int seconds) {
    now = now.add(Duration(seconds: seconds));
  }

  // 5초보다 짧은 간격으로 신호를 수신하여 10초까지 근접을 유지한다.
  void confirm(int id) {
    expect(tracker.observe(id, -60), ProximityState.candidate);
    advance(4);
    expect(tracker.observe(id, -60), isNull);
    advance(4);
    expect(tracker.observe(id, -70), isNull);
    advance(2);
    expect(tracker.observe(id, -60), ProximityState.confirmed);
  }

  setUp(() {
    now = DateTime.utc(2026, 1, 1);
    tracker = ProximityTracker<int>(now: () => now);
  });

  test('RSSI 기준보다 약한 신호는 후보에 포함하지 않는다', () {
    expect(tracker.observe(101, -71), isNull);
    expect(tracker.candidateCount, 0);
    expect(tracker.observe(101, -70), ProximityState.candidate);
    expect(tracker.candidateCount, 1);
  });

  test('확정되지 않은 후보가 만료되면 이력을 저장하지 않는다', () {
    tracker.observe(101, -60);
    advance(5);
    expect(tracker.removeExpired(), [101]);
    expect(tracker.candidateCount, 0);
    expect(tracker.sessions, isEmpty);
  });

  test('10초에 근접이 확정되고, 마지막 감지 시각까지 이력으로 저장한다', () {
    final startedAt = now;
    confirm(101);
    expect(tracker.candidateCount, 0);
    expect(tracker.confirmedCount, 1);
    expect(tracker.sessions, isEmpty);

    advance(3);
    expect(tracker.observe(101, -60), isNull);
    final endedAt = now;
    advance(4);
    expect(tracker.removeExpired(), isEmpty);
    advance(1);
    expect(tracker.removeExpired(), [101]);

    final session = tracker.sessions.single;
    expect(session.participantId, 101);
    expect(session.startedAt, startedAt);
    expect(session.endedAt, endedAt);
    expect(session.duration, const Duration(seconds: 13));
    expect(tracker.confirmedCount, 0);
  });

  test('약한 신호는 마지막 감지 시각을 연장하지 않는다', () {
    confirm(101);
    final lastQualifiedSignal = now;
    advance(4);
    expect(tracker.observe(101, -71), isNull);
    advance(1);
    expect(tracker.removeExpired(), [101]);
    expect(tracker.sessions.single.endedAt, lastQualifiedSignal);
  });

  test('시간이 만료된 후보가 다시 감지되면 새로운 후보가 된다', () {
    tracker.observe(101, -60);
    advance(5);
    expect(tracker.observe(101, -60), ProximityState.candidate);
    expect(tracker.candidateCount, 1);
    expect(tracker.sessions, isEmpty);
    advance(4);
    expect(tracker.observe(101, -60), isNull);
    advance(4);
    expect(tracker.observe(101, -60), isNull);
    advance(2);
    expect(tracker.observe(101, -60), ProximityState.confirmed);
  });

  test('만료 처리 전 재감지되어도 기존 확정 이력을 잃지 않는다', () {
    confirm(101);
    final oldEnd = now;
    advance(5);
    final newStart = now;
    confirm(101);

    expect(tracker.sessions.single.endedAt, oldEnd);
    tracker.finishAll();
    expect(tracker.sessions.length, 2);
    expect(tracker.sessions.last.startedAt, newStart);
    expect(tracker.sessions.last.participantId, 101);
  });

  test('직접 종료할 때 확정 상태만 저장하고 중복 저장하지 않는다', () {
    confirm(101);
    tracker.observe(102, -60);
    tracker.finishAll();
    tracker.finishAll();
    advance(5);
    expect(tracker.removeExpired(), isEmpty);
    expect(tracker.sessions.single.participantId, 101);
    expect(tracker.sessions.single.duration.inSeconds, 10);
    expect(tracker.candidateCount, 0);
    expect(tracker.confirmedCount, 0);
  });

  test('서로 다른 참가자를 독립적으로 추적하고 이력을 보존한다', () {
    tracker.observe(101, -60);
    tracker.observe(102, -60);
    advance(4);
    tracker.observe(101, -60);
    tracker.observe(102, -60);
    advance(4);
    tracker.observe(101, -60);
    tracker.observe(102, -60);
    advance(2);
    tracker.observe(101, -60);
    tracker.observe(102, -60);
    expect(tracker.confirmedCount, 2);

    tracker.finishAll();
    expect(tracker.sessions.map((s) => s.participantId), [101, 102]);
    expect(tracker.sessions.every((s) => s.duration.inSeconds == 10), isTrue);
  });

  test('외부에서 이력 리스트를 수정하지 못한다', () {
    confirm(101);
    tracker.finishAll();
    expect(() => tracker.sessions.clear(), throwsUnsupportedError);
    expect(
      () => tracker.sessions.add(
        ProximitySession<int>(participantId: 102, startedAt: now, endedAt: now),
      ),
      throwsUnsupportedError,
    );
    expect(tracker.sessions.length, 1);
  });
}
