/// 점수판의 점수. 어느 참여자가 보더라도 항상 "등록자 팀 : 상대 팀" 순서입니다.
class MatchScore {
  const MatchScore({this.left = 0, this.right = 0, this.sets = const []});

  final int left;
  final int right;

  /// 끝난 세트의 점수.
  final List<(int, int)> sets;

  static const maxPoint = 99;
  static const maxSets = 5;

  factory MatchScore.fromMatch(dynamic match) => MatchScore(
    left: (match['myScore'] as num?)?.toInt() ?? 0,
    right: (match['opponentScore'] as num?)?.toInt() ?? 0,
    sets: [
      for (final part in (match['setScores'] ?? '').toString().split(','))
        if (part.split(':') case [final a, final b])
          (int.tryParse(a) ?? 0, int.tryParse(b) ?? 0),
    ],
  );

  int get leftSets => sets.where((set) => set.$1 > set.$2).length;
  int get rightSets => sets.where((set) => set.$2 > set.$1).length;
  bool get isEmpty => left == 0 && right == 0 && sets.isEmpty;

  /// 21점에서 2점 차, 또는 30점이면 배드민턴 한 세트가 끝납니다.
  bool get setWon {
    final high = left > right ? left : right;
    return high >= 30 || (high >= 21 && (left - right).abs() >= 2);
  }

  bool get canEndSet => left != right && sets.length < maxSets;

  /// 세트를 기록했으면 세트 수로, 한 세트만 했으면 점수로 승패를 정합니다.
  int get winner =>
      sets.isEmpty ? left.compareTo(right) : leftSets.compareTo(rightSets);

  String get summary =>
      sets.isEmpty ? '$left : $right' : '$leftSets : $rightSets';
  String get setText =>
      [for (final set in sets) '${set.$1}:${set.$2}'].join(',');

  MatchScore add({int left = 0, int right = 0}) => MatchScore(
    left: (this.left + left).clamp(0, maxPoint),
    right: (this.right + right).clamp(0, maxPoint),
    sets: sets,
  );

  MatchScore endSet() =>
      canEndSet ? MatchScore(sets: [...sets, (left, right)]) : this;

  /// [score]가 null이면 해당 세트를 지웁니다.
  MatchScore changeSet(int index, (int, int)? score) => MatchScore(
    left: left,
    right: right,
    sets: [
      for (final (i, set) in sets.indexed)
        if (i != index) set else ?score,
    ],
  );

  /// 여러 세트를 했다면 진행 중이던 마지막 세트까지 넣어 마무리합니다.
  MatchScore finish() => sets.isEmpty ? this : endSet();
}

/// 점수를 마무리했거나 등록한 종료 시간이 지난 경기.
bool isMatchOver(dynamic match) {
  if (match['status'] == 'COMPLETED') return true;
  final raw = (match['matchDate'] ?? '').toString();
  if (raw.length < 10) return false;
  final datePart = raw.substring(0, 10);
  String endHm = '23:59';
  final endTimeField = (match['endTime'] ?? '').toString().trim();
  if (endTimeField.length >= 5) {
    endHm = endTimeField.substring(0, 5);
  } else if (raw.contains('~') && raw.length >= 24) {
    endHm = raw.substring(19, 24);
  }
  final parsed = DateTime.tryParse('${datePart}T$endHm:00');
  if (parsed == null) return false;
  return DateTime.now().isAfter(parsed);
}

/// 점수가 저장된 경기. 함께한 참가자의 기록이므로 참가를 취소하거나 삭제할 수 없습니다.
bool isMatchScored(dynamic match) =>
    ((match['scoreVersion'] as num?)?.toInt() ?? 0) > 0;

/// 단식 2명, 복식 4명. 다른 종류는 정원을 알 수 없어 null.
int? _matchCapacity(dynamic match) => switch (match['matchType']) {
  '단식' => 2,
  '복식' => 4,
  _ => null,
};

bool isMatchFull(dynamic match) {
  final capacity = _matchCapacity(match);
  return capacity != null && _matchPeople(match) >= capacity;
}

int _matchPeople(dynamic match) =>
    (match['participantCount'] as num?)?.toInt() ?? 1;

/// 필요한 인원이 모였는지 함께 보여 줍니다.
String matchPeopleLabel(dynamic match) {
  final people = _matchPeople(match), capacity = _matchCapacity(match);
  if (capacity == null || isMatchOver(match)) return '참여 $people명';
  return '${people < capacity ? '인원 대기' : '인원 확정'} $people/$capacity명';
}

bool isMatchParticipant(dynamic match, String userId) =>
    match['joined'] == true || match['hostId'] == userId;

/// 보는 사람의 자리: -1은 왼쪽(등록자 팀), 1은 오른쪽, 0은 알 수 없음.
/// 복식은 누가 누구와 한 팀인지 저장하지 않으므로 등록자만 알 수 있습니다.
int matchViewerSide(dynamic match, String userId) {
  if (match['hostId'] == userId) return -1;
  final count = (match['participantCount'] as num?)?.toInt() ?? 0;
  return match['matchType'] == '단식' && match['joined'] == true && count <= 2
      ? 1
      : 0;
}

(String, String) matchSideLabels(dynamic match, String userId) {
  final singles = match['matchType'] == '단식';
  return switch (matchViewerSide(match, userId)) {
    -1 => (singles ? '나' : '우리 팀', singles ? '상대' : '상대 팀'),
    1 => ('상대', '나'),
    _ => (singles ? '등록자' : '등록자 팀', singles ? '상대' : '상대 팀'),
  };
}
