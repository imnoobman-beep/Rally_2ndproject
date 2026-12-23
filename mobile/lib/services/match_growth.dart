import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import 'court_tracking.dart';
import 'guest_records.dart';
import 'movement_coach.dart';
import 'player_report.dart';

class MatchGrowth {
  final String key;
  final bool doubles;
  final int player;
  final Map<String, double> metrics;
  final Map<String, String> posture;
  List<AttackAttempt>? attackAttempts;

  final bool comparable;

  MatchGrowth(
    this.key,
    this.doubles,
    this.player,
    this.metrics,
    this.posture, {
    this.comparable = true,
  });

  static MatchGrowth? fromTracker(
    String key,
    CourtTracker t,
    int id, {
    bool allowPreview = false,
  }) {
    final report = PlayerReport(t, id);
    if (!report.eligible || report.segments == 0) {
      if (!allowPreview) return null;
      return MatchGrowth(
        key,
        report.doubles,
        id,
        {
          if (report.observed > 0)
            for (final (i, name) in PlayerReport.zones.indexed)
              '$name 비중': 100 * report.share(i),
        },
        {},
        comparable: false,
      );
    }
    final coach = MovementCoach(t, report);
    final details = coach.details;
    return MatchGrowth(key, report.doubles, id, {
      if (t.attackAttempts[id] case final attacks?)
        '공격 시도 횟수': attacks.length.toDouble(),
      '분당 이동거리': report.meters * 60000 / (report.segments * stepMs),
      for (final (i, name) in PlayerReport.zones.indexed)
        '$name 비중': 100 * report.share(i),
      if (details.peakSpeed case final value?) '최고 이동 속도': value,
      if (details.activityConsistency case final value?) '활동 일관성': value,
      if (details.visitedCells case final value?) '코트 사용 범위': value.toDouble(),
      if (coach.returns >= 3) '중앙 복귀': coach.medianSeconds!,
      if (coach.pairReliable && coach.spacing != null) '파트너 간격': coach.spacing!,
    }, coach.postureSummary)..attackAttempts = t.attackAttempts[id];
  }

  static Future<List<MatchGrowth>> load(
    LazyBox<String> box,
    Map<String, int> rows,
  ) async {
    final list = <MatchGrowth>[];
    for (final e in rows.entries) {
      try {
        final tracker = await GuestRecords.read(box, e.key);
        if (tracker.myPlayer != e.value) continue;
        final item = fromTracker(e.key, tracker, e.value, allowPreview: true);
        if (item != null) list.add(item);
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      } on RangeError {
        continue;
      } on StateError {
        continue;
      }
    }
    return list;
  }

  String get date =>
      DateTime.fromMicrosecondsSinceEpoch(jsonDecode(key)[0])
          .toString()
          .substring(0, 16);
  String get duration {
    final seconds = (jsonDecode(key)[2] as int) ~/ 1000;
    return '${seconds ~/ 60}분 ${seconds % 60}초';
  }

  String get name {
    final meta = jsonDecode(key);
    final title = utf8.decode(base64Url.decode(meta[3]));
    return title.isEmpty ? (doubles ? '복식' : '단식') : title;
  }

  static String unit(String label) => switch (label) {
    '공격 시도 횟수' => '회',
    '분당 이동거리' => 'm/분',
    '중앙 복귀' => '초',
    '최고 이동 속도' => 'm/s',
    '코트 사용 범위' => '칸',
    '파트너 간격' => 'm',
    _ => '%',
  };
  String display(String name) {
    final v = metrics[name];
    if (v == null) return '—';
    if (name == '공격 시도 횟수') return '${v.toInt()}회';
    if (name == '코트 사용 범위') return '${v.toInt()}/9칸';
    return '${v.toStringAsFixed(name == "중앙 복귀" || name == "파트너 간격" ? 2 : 1)} ${unit(name)}';
  }

  Map<String, String> get facts => {
    for (final name in metrics.keys) name: display(name),
    ...posture,
  };

  String compare(MatchGrowth previous) {
    final a = previous.metrics['중앙 복귀'], b = metrics['중앙 복귀'];
    if (a != null && b != null && a != b) {
      return '중앙으로 돌아오는 데 걸린 시간이 이전보다 ${(b - a).abs().toStringAsFixed(2)}초 ${b < a ? "짧아졌어요" : "길어졌어요"}. 출발 위치와 이동 경로도 함께 살펴보세요.';
    }
    final zones = PlayerReport.zones.map((z) => '$z 비중');
    double delta(String z) => metrics[z]! - previous.metrics[z]!;
    final z = zones.reduce((a, b) => delta(a).abs() >= delta(b).abs() ? a : b);
    if (delta(z).abs() >= 1) {
      return '${z.split(" ").first}에 머문 비율이 ${previous.display(z)}에서 ${display(z)}로 ${delta(z) > 0 ? "늘었어요" : "줄었어요"}. 다음 경기에서는 그 위치에서 첫발을 어느 쪽으로 내딛는지 살펴보세요.';
    }
    final d = metrics['분당 이동거리']! - previous.metrics['분당 이동거리']!;
    return d.abs() < 0.1
        ? '이전 영상과 코트 위치 비중과 분당 이동거리가 비슷해요.'
        : '이전보다 1분에 약 ${d.abs().toStringAsFixed(1)}m ${d > 0 ? "더" : "덜"} 움직였어요. 휴식 시간과 상대의 플레이에 따라서도 달라질 수 있어요.';
  }
}
