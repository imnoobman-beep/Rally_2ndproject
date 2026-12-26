import '../theme/app_text.dart';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../services/result_source.dart';

class AnalysisResultScreen extends StatefulWidget {
  final String videoId, title;
  final Color forest, lime, sand;
  final ResultSource source;
  const AnalysisResultScreen({
    super.key,
    required this.videoId,
    required this.title,
    required this.forest,
    required this.lime,
    required this.sand,
    this.source = const ServerResults(),
  });
  @override
  State<AnalysisResultScreen> createState() => _ResultState();
}

class _ResultState extends State<AnalysisResultScreen> {
  late Future<Report> request = widget.source.load(widget.videoId);
  int selected = 0;
  String number(dynamic value, String unit) =>
      value is num && value.isFinite ? '${value.toStringAsFixed(1)}$unit' : '—';
  String label(String id, Map p) {
    final side = p['side'] ?? id;
    final team = side == 'near'
        ? '가까운 쪽'
        : side == 'far'
        ? '먼 쪽'
        : '선수';
    return p['playerId'] == null ? team : '$team · ${p['playerId']}번';
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: AppText.family,
        fontSize: AppText.subtitleSize,
        fontWeight: AppText.subtitleWeight,
        color: widget.forest,
      ),
    ),
  );
  Widget metric(String name, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(name, style: const TextStyle(color: Colors.white)),
      const SizedBox(height: 6),
      Text(
        value,
        style: TextStyle(
          fontFamily: AppText.family,
          fontSize: AppText.subtitleSize,
          fontWeight: AppText.subtitleWeight,
          color: widget.lime,
        ),
      ),
    ],
  );
  Widget bar(String title, dynamic value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        SizedBox(width: 52, child: Text(title)),
        Expanded(
          child: LinearProgressIndicator(
            value: value is num ? (value / 100).clamp(0, 1).toDouble() : 0,
            minHeight: 9,
            color: widget.forest,
            backgroundColor: widget.sand,
          ),
        ),
        SizedBox(
          width: 72,
          child: Text(number(value, '%'), textAlign: TextAlign.end),
        ),
      ],
    ),
  );
  Widget heatmap(dynamic data) {
    const missing = Text('저장된 히트맵이 없어요.');
    if (data is! String) return missing;
    try {
      return Center(
        child: Image.memory(
          base64Decode(data),
          width: 210,
          fit: BoxFit.contain,
          errorBuilder: (_, e, s) => missing,
        ),
      );
    } on FormatException {
      return missing;
    }
  }

  Widget report(Report data) {
    final stats = data['statistics'] as Map;
    final players = stats['players'] as Map;
    final ids = players.keys.cast<String>().toList();
    final id = ids[selected];
    final p = players[id] as Map;
    final quality = stats['trackingQuality']?['players']?[id];
    final zone = p['zone'];
    final seconds = stats['durationSeconds'];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Text(
          widget.title,
          style: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.titleSize,
            fontWeight: AppText.titleWeight,
          ),
        ),
        Text('분석 구간 ${number(seconds, "초")} · ${ids.length}명'),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (int i = 0; i < ids.length; i++)
              ChoiceChip(
                label: Text(label(ids[i], players[ids[i]])),
                selected: i == selected,
                selectedColor: widget.lime,
                onSelected: (_) => setState(() => selected = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: widget.forest,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Wrap(
            spacing: 32,
            runSpacing: 16,
            children: [
              metric('이동 거리', number(p['totalDistance'], ' m')),
              metric('평균 속도', number(p['averageSpeedKmh'], ' km/h')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          quality == null
              ? '이 기록에는 추적 품질 정보가 없어요.'
              : '유효 추적 ${number(quality["usableRate"] * 100, "%")} · ${quality["eligible"] == true ? "코칭 기준 충족" : "추적이 불안정해 수치는 참고용이에요."}',
        ),
        heading('코트 위치 비율'),
        bar('전위', zone?['frontRate']),
        bar('중간', zone?['middleRate']),
        bar('후위', zone?['backRate']),
        const Divider(height: 28),
        bar('왼쪽', p['horizontal']?['leftRate']),
        bar('오른쪽', p['horizontal']?['rightRate']),
        heading('중앙 복귀'),
        Text(
          '${p["recovery"]?["recoveryCount"] ?? "—"}회   ·   평균 ${number(p["recovery"]?["averageRecoveryTime"], "초")}',
        ),
        heading('전체 선수 히트맵'),
        const Text('모든 선수의 위치를 합친 그림이에요.'),
        const SizedBox(height: 14),
        heatmap(data['heatmap']),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('분석 결과')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: FutureBuilder<Report>(
            future: request,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (s.hasData) return report(s.requireData);
              final error = s.error;
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    error is ResultIssue ? error.message : '서버 연결을 확인해 주세요.',
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      request = widget.source.load(widget.videoId);
                    }),
                    child: const Text('다시 시도'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
