enum ProximityState { candidate, confirmed }

class ProximityRecord {
  final DateTime firstSeen;
  DateTime lastSeen;

  ProximityState state = ProximityState.candidate;

  ProximityRecord({required this.firstSeen, required this.lastSeen});
}

class ProximityTracker {
  final int minRssi = -70;
  final Duration confirmTime = const Duration(seconds: 10);
  final Duration timeout = const Duration(seconds: 5);

  final Map<String, ProximityRecord> _records = {};

  ProximityState? observe(String deviceId, int rssi) {
    if (rssi < minRssi) return null;

    final now = DateTime.now();
    final record = _records[deviceId];

    // 최초 감지 또는 기존 신호 유효기간 만료
    if (record == null || now.difference(record.lastSeen) >= timeout) {
      _records[deviceId] = ProximityRecord(firstSeen: now, lastSeen: now);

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

  // 일정 시간 동안 근접 신호가 없는 기기 제거
  List<String> removeExpired() {
    final now = DateTime.now();

    final expired = _records.entries
        .where((entry) => now.difference(entry.value.lastSeen) >= timeout)
        .map((entry) => entry.key)
        .toList();

    for (final id in expired) {
      _records.remove(id);
    }

    return expired;
  }

  void clear() {
    _records.clear();
  }
}
