/// A confirmed interval; use account labels returned by the authorized API.
class ClubActivityInterval {
  final String peer, peerKey;
  final int start, end;
  const ClubActivityInterval(this.peer, this.start, this.end, {String? peerKey})
    : peerKey = peerKey ?? peer;
}

class ClubActivitySummary {
  final String peer, peerKey;
  final int durationMs, intervals;
  const ClubActivitySummary(
    this.peer,
    this.durationMs,
    this.intervals, {
    String? peerKey,
  }) : peerKey = peerKey ?? peer;
}

/// Clip at local day boundaries, then union overlapping/adjacent intervals per
/// participant. Gaps are never counted as activity.
List<ClubActivitySummary> summarizeClubActivity(
  Iterable<ClubActivityInterval> records,
  int fromMs,
  int toMs,
) {
  if (toMs <= fromMs) throw ArgumentError('Invalid interval');
  final groups = <String, List<ClubActivityInterval>>{};
  for (final record in records) {
    final start = record.start < fromMs ? fromMs : record.start;
    final end = record.end > toMs ? toMs : record.end;
    if (start >= end) continue;
    (groups[record.peerKey] ??= []).add(
      ClubActivityInterval(record.peer, start, end, peerKey: record.peerKey),
    );
  }
  final result = <ClubActivitySummary>[];
  for (final entry in groups.entries) {
    final intervals = entry.value..sort((a, b) => a.start.compareTo(b.start));
    int start = intervals.first.start,
        end = intervals.first.end,
        total = 0,
        count = 1;
    for (final interval in intervals.skip(1)) {
      if (interval.start <= end) {
        if (interval.end > end) end = interval.end;
      } else {
        total += end - start;
        start = interval.start;
        end = interval.end;
        count++;
      }
    }
    result.add(
      ClubActivitySummary(
        intervals.first.peer,
        total + end - start,
        count,
        peerKey: entry.key,
      ),
    );
  }
  result.sort((a, b) {
    final duration = b.durationMs.compareTo(a.durationMs);
    if (duration != 0) return duration;
    final label = a.peer.compareTo(b.peer);
    return label == 0 ? a.peerKey.compareTo(b.peerKey) : label;
  });
  return result;
}
