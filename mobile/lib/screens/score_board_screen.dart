import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';
import '../services/match_score.dart';
import '../widgets/score_board.dart';
import '../widgets/score_photo_input.dart';

/// 경기 전·중·후에 참여자가 점수를 세고 고치는 화면. 저장하면 true를 돌려줍니다.
class ScoreBoardScreen extends StatefulWidget {
  const ScoreBoardScreen({
    super.key,
    required this.match,
    required this.userId,
    required this.completed,
  });

  final dynamic match;
  final String userId;
  final bool completed;

  @override
  State<ScoreBoardScreen> createState() => _ScoreBoardScreenState();
}

class _ScoreBoardScreenState extends State<ScoreBoardScreen> {
  static const forest = Color(0xff123e2c);

  late MatchScore _score = MatchScore.fromMatch(widget.match);
  late int _version = (widget.match['scoreVersion'] as num?)?.toInt() ?? 0;
  bool _dirty = false;
  bool _saved = false;
  bool _saving = false;

  int get _id => (widget.match['id'] as num).toInt();

  void _change(MatchScore next) {
    if (_saving) return;
    setState(() {
      _score = next;
      _dirty = true;
    });
  }

  void _notice(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save({bool finish = false}) async {
    if (_saving) return;
    final score = finish ? _score.finish() : _score;
    setState(() => _saving = true);
    final result = await MatchApi.saveScore(
      _id,
      score,
      version: _version,
      finish: finish,
    );
    if (!mounted) return;
    if (result.version case final version?) {
      setState(() {
        _score = score;
        _version = version;
        _dirty = false;
        _saved = true;
        _saving = false;
      });
      if (finish || widget.completed) {
        Navigator.pop(context, true);
      } else {
        _notice('점수를 저장했어요.');
      }
      return;
    }
    if (result.conflict) {
      await _resolveConflict(finish);
    } else {
      _notice(result.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  /// 다른 참여자가 먼저 저장한 점수를 말없이 덮어쓰지 않습니다.
  Future<void> _resolveConflict(bool finish) async {
    final matches = await MatchApi.fetchMatches(memberId: widget.userId);
    if (!mounted) return;
    final latest = matches?.where((m) => m['id'] == _id).firstOrNull;
    if (latest == null) {
      _notice('최신 점수를 불러오지 못했어요. 다시 시도해 주세요.');
      return;
    }
    final theirs = MatchScore.fromMatch(latest);
    final useTheirs = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('다른 참여자가 먼저 점수를 저장했어요'),
        content: Text(
          '저장된 점수  ${_describe(theirs)}\n내가 센 점수  ${_describe(_score)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('내 점수 유지'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('저장된 점수 불러오기'),
          ),
        ],
      ),
    );
    if (!mounted || useTheirs == null) return;
    setState(() {
      _version = (latest['scoreVersion'] as num?)?.toInt() ?? 0;
      _saved = true; // 목록도 최신 점수로 다시 읽게 합니다.
      if (useTheirs) {
        _score = theirs;
        _dirty = false;
      }
    });
    if (!useTheirs) _notice('저장을 한 번 더 누르면 내 점수로 바뀌어요.');
  }

  String _describe(MatchScore score) => [
    for (final set in score.sets) '${set.$1}:${set.$2}',
    if (score.sets.isEmpty || score.left + score.right > 0)
      '${score.left}:${score.right}',
  ].join(' / ');

  Future<void> _leave() async {
    if (_saving) return;
    if (_dirty) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('저장하지 않고 나갈까요?'),
          content: const Text('방금 바꾼 점수가 사라져요.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('계속 세기'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('나가기'),
            ),
          ],
        ),
      );
      if (leave != true || !mounted) return;
    }
    Navigator.pop(context, _saved);
  }

  Future<void> _editSet(int index) async {
    var (left, right) = _score.sets[index];
    final labels = matchSideLabels(widget.match, widget.userId);
    final next = await showDialog<MatchScore>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          Widget row(String label, int value, ValueChanged<int> change) => Row(
            children: [
              Expanded(child: Text(label)),
              IconButton(
                tooltip: '$label 1점 빼기',
                onPressed: value > 0 ? () => change(value - 1) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.subtitleSize,
                    fontWeight: AppText.subtitleWeight,
                  ),
                ),
              ),
              IconButton(
                tooltip: '$label 1점 더하기',
                onPressed: value < MatchScore.maxPoint
                    ? () => change(value + 1)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          );
          return AlertDialog(
            title: Text('${index + 1}세트 점수 고치기'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row(labels.$1, left, (v) => update(() => left = v)),
                row(labels.$2, right, (v) => update(() => right = v)),
              ],
            ),
            actions: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () =>
                    Navigator.pop(context, _score.changeSet(index, null)),
                child: const Text('세트 삭제'),
              ),
              FilledButton(
                onPressed: left == right
                    ? null
                    : () => Navigator.pop(
                        context,
                        _score.changeSet(index, (left, right)),
                      ),
                child: const Text('확인'),
              ),
            ],
          );
        },
      ),
    );
    if (next != null && mounted) _change(next);
  }

  @override
  Widget build(BuildContext context) {
    final labels = matchSideLabels(widget.match, widget.userId);
    Widget minus(bool left) {
      final value = left ? _score.left : _score.right;
      return Expanded(
        child: OutlinedButton.icon(
          key: ValueKey(left ? 'minus-left' : 'minus-right'),
          onPressed: _saving || value == 0
              ? null
              : () => _change(
                  _score.add(left: left ? -1 : 0, right: left ? 0 : -1),
                ),
          icon: const Icon(Icons.remove),
          label: const Text('1점 빼기'),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('점수판')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    (widget.match['title'] ?? '').toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.subtitleSize,
                      fontWeight: AppText.subtitleWeight,
                      color: RallyDesign.green,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '노란 숫자를 누르면 1점 올라가요. 가운데는 딴 세트 수예요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.detailSize,
                      fontWeight: AppText.detailWeight,
                      color: RallyDesign.muted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ScoreBoard(
                    score: _score,
                    labels: labels,
                    onAdd: (left) => _change(
                      _score.add(left: left ? 1 : 0, right: left ? 0 : 1),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ScorePhotoInput(
                    maxPairs: _score.sets.isEmpty ? MatchScore.maxSets : 1,
                    maxScore: MatchScore.maxPoint,
                    allowTies: true,
                    enabled: !_saving,
                    sideLabels: labels,
                    onRead: (pairs) {
                      if (pairs.length > 1) {
                        _change(MatchScore(sets: pairs));
                        return;
                      }
                      final (left, right) = pairs.single;
                      _change(
                        MatchScore(left: left, right: right, sets: _score.sets),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      minus(true),
                      const SizedBox(width: 12),
                      minus(false),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    style: _score.setWon
                        ? FilledButton.styleFrom(
                            backgroundColor: const Color(0xffd5f347),
                            foregroundColor: forest,
                          )
                        : null,
                    onPressed: _saving || !_score.canEndSet
                        ? null
                        : () => _change(_score.endSet()),
                    icon: const Icon(Icons.flag_outlined),
                    label: Text(
                      _score.sets.length >= MatchScore.maxSets
                          ? '세트는 ${MatchScore.maxSets}개까지 기록해요'
                          : '${_score.sets.length + 1}세트 끝내고 다음 세트',
                    ),
                  ),
                  if (_score.sets.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text(
                      '끝난 세트 (누르면 고칠 수 있어요)',
                      style: TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.detailSize,
                        fontWeight: AppText.detailWeight,
                        color: RallyDesign.muted,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (i, set) in _score.sets.indexed)
                          ActionChip(
                            avatar: const Icon(Icons.edit, size: 15),
                            label: Text('${i + 1}세트  ${set.$1}:${set.$2}'),
                            onPressed: _saving ? null : () => _editSet(i),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (widget.completed)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: forest,
                        minimumSize: const Size(0, 50),
                      ),
                      onPressed: _saving || !_dirty
                          ? null
                          : () => _save(finish: true),
                      child: Text(_saving ? '저장 중…' : '수정한 점수 저장'),
                    )
                  else ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                      ),
                      onPressed: _saving || !_dirty ? null : _save,
                      child: Text(_saving ? '저장 중…' : '지금 점수 저장 (경기 계속)'),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: forest,
                        minimumSize: const Size(0, 50),
                      ),
                      onPressed: _saving ? null : () => _save(finish: true),
                      child: const Text('점수 저장하고 경기 완료'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
