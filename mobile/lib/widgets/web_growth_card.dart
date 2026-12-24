import 'package:material_ui/material_ui.dart';

import '../services/analysis_api.dart';
import '../services/result_source.dart';
import 'growth_radar.dart';

class WebGrowthCard extends StatefulWidget {
  const WebGrowthCard({super.key, required this.signedIn});

  final bool signedIn;

  @override
  State<WebGrowthCard> createState() => _WebGrowthCardState();
}

class _WebGrowthCardState extends State<WebGrowthCard> {
  static const _axes = ['이동 거리', '평균 속도', '전위 비중', '중위 비중', '후위 비중'];
  String _axis = _axes.first;
  String? _videoId;
  String? _playerId;
  Future<Report>? _report;
  late var _videos = _loadVideos();

  Future<List<Map<String, dynamic>>> _loadVideos() async {
    if (!widget.signedIn) return [];
    final rows = await AnalysisApi.getAnalysisList().timeout(
      const Duration(seconds: 15),
    );
    return rows
        .where(
          (row) =>
              row['status'] == 'COMPLETED' &&
              (row['videoId']?.toString().isNotEmpty ?? false),
        )
        .toList();
  }

  void _selectVideo(String id) {
    _videoId = id;
    _playerId = null;
    _report = const ServerResults().load(id);
  }

  Map<String, double> _metrics(Object? value) {
    if (value is! Map) return {};
    final zone = value['zone'];
    final raw = [
      value['totalDistance'],
      value['averageSpeedKmh'],
      if (zone is Map) ...[
        zone['frontRate'],
        zone['middleRate'],
        zone['backRate'],
      ],
    ];
    return {
      for (final (i, metric) in raw.indexed)
        if (metric is num && metric.isFinite && metric >= 0)
          _axes[i]: metric.toDouble(),
    };
  }

  Widget _radar({
    Map<String, double>? values,
    Map<String, double> limits = const {},
  }) => GrowthRadar.server(
    metrics: values,
    limits: limits,
    names: _axes,
    selected: _axis,
    onSelect: (axis) => setState(() => _axis = axis),
  );

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      initiallyExpanded: true,
      leading: const Icon(Icons.analytics_outlined),
      title: const Text('내 영상 기록'),
      subtitle: const Text('웹 서버 분석 · 선수별 오각형 그래프'),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _videos,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Column(
                children: [
                  _radar(),
                  TextButton(
                    onPressed: () => setState(() => _videos = _loadVideos()),
                    child: const Text('분석 목록을 읽지 못했어요. 다시 시도'),
                  ),
                ],
              );
            }
            final videos = snapshot.data ?? const [];
            if (videos.isEmpty) {
              return Column(
                children: [
                  _radar(),
                  Text(
                    widget.signedIn
                        ? '영상분석 탭에서 서버 분석을 완료하면 그래프에 수치가 표시돼요.'
                        : '로그인하고 서버 영상분석을 완료하면 수치를 볼 수 있어요.',
                  ),
                ],
              );
            }
            final ids = <String, String>{
              for (final row in videos)
                row['videoId'].toString(): (row['title'] ?? '제목 없음').toString(),
            };
            if (!ids.containsKey(_videoId)) _selectVideo(ids.keys.first);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButton<String>(
                  isExpanded: true,
                  value: _videoId,
                  items: [
                    for (final entry in ids.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) setState(() => _selectVideo(id));
                  },
                ),
                FutureBuilder<Report>(
                  future: _report,
                  builder: (context, result) {
                    if (result.connectionState != ConnectionState.done) {
                      return const LinearProgressIndicator();
                    }
                    if (result.hasError) {
                      return Column(
                        children: [
                          _radar(),
                          TextButton(
                            onPressed: () =>
                                setState(() => _selectVideo(_videoId!)),
                            child: const Text('분석 결과를 읽지 못했어요. 다시 시도'),
                          ),
                        ],
                      );
                    }
                    final stats = result.data?['statistics'] as Map;
                    final players = stats['players'] as Map;
                    final id = players.containsKey(_playerId)
                        ? _playerId!
                        : players.keys.first.toString();
                    final limits = <String, double>{};
                    for (final player in players.values) {
                      for (final m in _metrics(player).entries) {
                        if (m.value > (limits[m.key] ?? 0)) {
                          limits[m.key] = m.value;
                        }
                      }
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final key in players.keys.cast<String>())
                              ChoiceChip(
                                label: Text(
                                  '선수 ${players[key]?['playerId'] ?? key}',
                                ),
                                selected: key == id,
                                onSelected: (_) =>
                                    setState(() => _playerId = key),
                              ),
                          ],
                        ),
                        _radar(values: _metrics(players[id]), limits: limits),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
