import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'api_endpoint.dart';

enum TrainingKind {
  warmup('준비 운동', 'TACTIC'),
  routine('훈련 루틴', 'DRILL');

  const TrainingKind(this.label, this.wire);
  final String label, wire;
}

enum TrainingLevel {
  beginner('초급'),
  intermediate('중급'),
  advanced('상급');

  const TrainingLevel(this.label);
  final String label;
}

typedef TrainingStep = ({String title, int minutes, bool cooldown});

class PracticeTraining {
  const PracticeTraining({
    required this.id,
    required this.title,
    required this.kind,
    required this.level,
    required this.steps,
  });

  final String id, title;
  final TrainingKind kind;
  final TrainingLevel level;
  final List<TrainingStep> steps;

  int get minutes => steps
      .where((step) => !step.cooldown)
      .fold(0, (sum, step) => sum + step.minutes);
  int get cooldownMinutes => steps
      .where((step) => step.cooldown)
      .fold(0, (sum, step) => sum + step.minutes);

  String encode() => jsonEncode({
    'format': 'rally-practice-v1',
    'level': level.name,
    'steps': [
      for (final step in steps)
        {
          'title': step.title,
          'minutes': step.minutes,
          'cooldown': step.cooldown,
        },
    ],
  });

  static PracticeTraining? parse({
    required String id,
    required String title,
    required TrainingKind kind,
    required String body,
  }) {
    try {
      final data = jsonDecode(body);
      if (data is! Map || data['format'] != 'rally-practice-v1') return null;
      final level = TrainingLevel.values.byName(data['level'] as String);
      final steps = [
        for (final Map step in data['steps'] as List)
          (
            title: (step['title'] as String).trim(),
            minutes: step['minutes'] as int,
            cooldown: step['cooldown'] == true,
          ),
      ];
      if (steps.isEmpty ||
          !steps.any((step) => !step.cooldown) ||
          steps.any(
            (step) =>
                step.title.isEmpty || step.minutes < 1 || step.minutes > 180,
          )) {
        return null;
      }
      return PracticeTraining(
        id: id,
        title: title,
        kind: kind,
        level: level,
        steps: steps,
      );
    } catch (_) {
      return null;
    }
  }
}

Future<List<PracticeTraining>> loadPracticeTraining() async {
  final response = await http
      .get(Uri.parse('$rallyApi/practice-training'))
      .timeout(const Duration(seconds: 12));
  if (response.statusCode != 200) throw StateError('훈련 목록을 불러오지 못했습니다.');
  final rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
  return [
    for (final Map row in rows)
      ?PracticeTraining.parse(
        id: row['id'].toString(),
        title: row['title'] as String,
        kind: TrainingKind.values.firstWhere(
          (kind) => kind.wire == row['kind'],
        ),
        body: row['detail'] as String,
      ),
  ];
}

List<PracticeTraining> dailyPracticeTraining(
  List<PracticeTraining> catalogue,
  DateTime now,
) {
  final random = Random(now.year * 10000 + now.month * 100 + now.day);
  final selected = <PracticeTraining>[];
  for (final kind in TrainingKind.values) {
    final items = catalogue.where((item) => item.kind == kind).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (items.isNotEmpty) selected.add(items[random.nextInt(items.length)]);
  }
  return selected;
}
