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
  static final _axes = GrowthRadar.axes();
  String _axis = _axes.first;
  String? _videoId;
  String? _playerId;
  final _reports = <String, Future<Report>>{};
  bool _doubles = false;
  late var _videos = _loadVideos();

  Future<List<Map<String, dynamic>>> _loadVideos() async {
    if (!widget.signedIn) return [];
    final rows = await AnalysisApi.getAnalysisList().timeout(
      const Duration(seconds: 15),
    );
    final completed = rows
        .where(
          (row) =>
              row['status'] == 'COMPLETED' &&
              (row['videoId']?.toString().isNotEmpty ?? false),
        )
        .toList();
    final classified = <Map<String, dynamic>>[];
    for (final row in completed) {
      final id = row['videoId'].toString();
      try {
        final report = await _loadReport(id);
        final stats = report['statistics'] as Map;
        classified.add({...row, 'doubles': stats['mode'] == 'doubles'});
      } on Exception {
        _reports.remove(id);
      }
    }
    if (completed.isNotEmpty && classified.isEmpty) {
      throw const ResultIssue('저장된 결과를 불러오지 못했어요.');
    }
    return classified;
  }

  Future<Report> _loadReport(String id) =>
      _reports.putIfAbsent(id, () => const ServerResults().load(id));

  void _selectVideo(String id) {
    _videoId = id;
    _playerId = null;
  }

  Map<String, double> _metrics(Object? value) {
    if (value is! Map) return {};
    final raw = [
      value['attackAttemptCount'],
      value['activityConsistency'],
      value['peakSpeedMs'],
      value['visitedCells'],
      value['centralReturnSeconds'],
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
      leading: const Icon(Icons.sports_tennis),
      title: const Text('내 영상 기록'),
      subtitle: const Text('영상별 성장 분석'),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: GrowthModeButtons(
            doubles: _doubles,
            onChanged: (mode) => setState(() {
              _doubles = mode;
              _videoId = null;
              _playerId = null;
              _axis = _axes.first;
            }),
          ),
        ),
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
                    onPressed: () => setState(() {
                      _reports.clear();
                      _videos = _loadVideos();
                    }),
                    child: const Text('분석 목록을 읽지 못했어요. 다시 시도'),
                  ),
                ],
              );
            }
            final videos = (snapshot.data ?? const <Map<String, dynamic>>[])
                .where((row) => row['doubles'] == _doubles)
                .toList();
            if (videos.isEmpty) {
              return Column(
                children: [
                  _radar(),
                  Text(
                    widget.signedIn
                        ? (_doubles ? '저장된 복식 영상이 없어요.' : '저장된 단식 영상이 없어요.')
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
                  future: _loadReport(_videoId!),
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
                    final stats = result.data?['statistics'];
                    final players = stats is Map ? stats['players'] : null;
                    if (players is! Map || players.isEmpty) return _radar();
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
