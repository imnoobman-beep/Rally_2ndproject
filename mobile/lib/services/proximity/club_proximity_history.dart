/// A confirmed interval; use account labels returned by the authorized API.
class ClubActivityInterval {
  final String peer;
  final int start, end;
  const ClubActivityInterval(this.peer, this.start, this.end);
}

class ClubActivitySummary {
  final String peer;
  final int durationMs, intervals;
  const ClubActivitySummary(this.peer, this.durationMs, this.intervals);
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
    (groups[record.peer] ??= []).add(
      ClubActivityInterval(record.peer, start, end),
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
    result.add(ClubActivitySummary(entry.key, total + end - start, count));
  }
  result.sort((a, b) {
    final duration = b.durationMs.compareTo(a.durationMs);
    return duration == 0 ? a.peer.compareTo(b.peer) : duration;
  });
  return result;
}
