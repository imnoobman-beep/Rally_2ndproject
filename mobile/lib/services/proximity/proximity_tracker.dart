import 'proximity_session.dart';

enum ProximityState { candidate, confirmed }

class ProximityRecord {
  final DateTime firstSeen;
  DateTime lastSeen;
  ProximityState state = ProximityState.candidate;

  ProximityRecord({required this.firstSeen, required this.lastSeen});
}

class ProximityTracker<T extends Object> {
  final int minRssi;
  final int exitRssi;
  final Duration confirmTime;
  final Duration timeout;

  final DateTime Function() _now;

  // 현재 감지 중인 참가자: 참가자 ID -> 근접 상태
  final Map<T, ProximityRecord> _records = {};

  // 종료된 근접 활동: 동일한 참가자와의 여러 활동도 각각 저장한다.
  final List<ProximitySession<T>> _sessions = [];

  // 실제 실행에서는 현재 시각을 사용하고 테스트에서는 시각을 직접 전달한다.
  ProximityTracker({
    DateTime Function()? now,
    this.minRssi = -70,
    int? exitRssi,
    this.confirmTime = const Duration(seconds: 10),
    this.timeout = const Duration(seconds: 5),
  }) : exitRssi = exitRssi ?? minRssi,
       _now = now ?? DateTime.now;

  bool accepts(T participantId, int rssi) {
    final record = _records[participantId];
    return rssi >=
        (record?.state == ProximityState.confirmed ? exitRssi : minRssi);
  }

  List<ProximitySession<T>> get sessions => List.unmodifiable(_sessions);
  int get completedCount => _sessions.length;

  Map<T, ProximityState> get activeParticipants => Map.unmodifiable(
    _records.map((id, record) => MapEntry(id, record.state)),
  );

  /// 근접이 확정된 참가자. 후보는 포함하지 않는다.
  Map<T, ProximityRecord> get confirmed => {
    for (final entry in _records.entries)
      if (entry.value.state == ProximityState.confirmed) entry.key: entry.value,
  };

  int get candidateCount => _records.values
      .where((record) => record.state == ProximityState.candidate)
      .length;

  int get confirmedCount => _records.values
      .where((record) => record.state == ProximityState.confirmed)
      .length;

  ProximityState? observe(T participantId, int rssi) {
    if (!accepts(participantId, rssi)) return null;

    final now = _now();
    final record = _records[participantId];
    // Ignore an older wall-clock reading instead of truncating a valid session.
    if (record != null && now.isBefore(record.lastSeen)) return null;

    // 최초 감지 또는 기존 신호 유효기간 만료
    if (record == null || now.difference(record.lastSeen) >= timeout) {
      // 타이머가 만료를 처리하기 전에 다시 탐지된 경우에도 기존 이력을 보존한다.
      _finish(participantId);
      if (rssi < minRssi) return null;
      _records[participantId] = ProximityRecord(firstSeen: now, lastSeen: now);
      return ProximityState.candidate;
    }

    // 최근 감지 시간 갱신
    record.lastSeen = now;

    // 근접 유지 시간 계산
    final duration = now.difference(record.firstSeen);

    if (record.state == ProximityState.candidate && duration >= confirmTime) {
      record.state = ProximityState.confirmed;
      return ProximityState.confirmed;
    }

    return null;
  }

  // 일정 시간 동안 근접 신호가 없는 참가자 제거
  List<T> removeExpired() {
    final now = _now();
    final expired = _records.entries
        .where((entry) => now.difference(entry.value.lastSeen) >= timeout)
        .map((entry) => entry.key)
        .toList();

    for (final id in expired) {
      _finish(id);
    }
    return expired;
  }

  // 현재 감지 상태를 제거하고, 근접이 확정된 경우에만 이력으로 남긴다.
  void _finish(T participantId) {
    final record = _records.remove(participantId);
    if (record == null ||
        record.state != ProximityState.confirmed ||
        record.lastSeen.difference(record.firstSeen) < confirmTime) {
      return;
    }

    _sessions.add(
      ProximitySession<T>(
        participantId: participantId,
        startedAt: record.firstSeen,
        endedAt: record.lastSeen,
      ),
    );
  }

  // 사용자가 탐색을 중지했을 때 남은 근접 상태를 모두 마무리한다.
  void finishAll() {
    for (final id in _records.keys.toList()) {
      _finish(id);
    }
  }

  /// Eligibility changed; finish only the affected peer.
  void finishParticipant(T participantId) => _finish(participantId);
}
