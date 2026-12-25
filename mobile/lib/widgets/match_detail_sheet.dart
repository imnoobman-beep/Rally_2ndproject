import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'score_photo_input.dart';

import '../services/match_api.dart';
import '../services/rally_calendar.dart';

class MatchDetailSheet extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final Color sandColor;
  final dynamic match;
  final bool isCompleted;
  final bool isHost;
  final bool canAddToCalendar;
  final RallyCalendar? calendar;
  final VoidCallback onReviewTap;
  final VoidCallback onChanged;

  const MatchDetailSheet({
    super.key,
    required this.forestColor,
    required this.limeColor,
    required this.sandColor,
    required this.match,
    required this.isCompleted,
    required this.isHost,
    required this.canAddToCalendar,
    this.calendar,
    required this.onReviewTap,
    required this.onChanged,
  });

  @override
  State<MatchDetailSheet> createState() => _MatchDetailSheetState();
}

class _MatchDetailSheetState extends State<MatchDetailSheet> {
  late final TextEditingController _myScoreCtrl;
  late final TextEditingController _oppScoreCtrl;
  bool _calendarBusy = false;
  bool _deleting = false;

  void _notice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addToCalendar(int id) async {
    setState(() => _calendarBusy = true);
    try {
      await widget.calendar!.addMatch(
        id,
        Map<String, dynamic>.from(widget.match as Map),
        widget.isHost ? CalendarKind.hosted : CalendarKind.joined,
      );
      if (mounted) _notice('홈 달력에 경기 일정이 저장됐어요.');
    } catch (_) {
      if (mounted) _notice('달력에 추가하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _calendarBusy = false);
    }
  }

  Future<void> _delete(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('등록한 경기를 삭제할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final calendar = widget.calendar;
    final onChanged = widget.onChanged;
    setState(() => _deleting = true);
    try {
      if (!await MatchApi.deleteMatch(id)) {
        if (mounted) _notice('경기를 삭제하지 못했어요. 다시 시도해 주세요.');
        return;
      }
      try {
        await calendar?.removeMatch(id);
      } catch (_) {
        if (mounted) _notice('경기는 삭제됐어요. 달력에서 일정을 직접 삭제해 주세요.');
      }
      if (mounted) Navigator.pop(context);
      onChanged();
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _myScoreCtrl = TextEditingController(
      text: (widget.match['myScore'] ?? 0).toString(),
    );
    _oppScoreCtrl = TextEditingController(
      text: (widget.match['opponentScore'] ?? 0).toString(),
    );
  }

  @override
  void dispose() {
    _myScoreCtrl.dispose();
    _oppScoreCtrl.dispose();
    super.dispose();
  }

  void _copyKakaoMapUrl() {
    final name = Uri.encodeComponent(
      (widget.match['locationName'] ?? '').toString(),
    );
    final lat = widget.match['latitude'];
    final lng = widget.match['longitude'];
    final url = (lat != null && lng != null && lat != 0 && lng != 0)
        ? 'https://map.kakao.com/link/map/$name,$lat,$lng'
        : 'https://map.kakao.com/link/search/$name';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('카카오맵 링크가 복사되었습니다!\n$url')));
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: widget.forestColor),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: widget.forestColor,
          ),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(color: Colors.black87)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final forest = widget.forestColor;
    final int myScore = (widget.match['myScore'] as num?)?.toInt() ?? 0;
    final int oppScore = (widget.match['opponentScore'] as num?)?.toInt() ?? 0;
    final int matchId = (widget.match['id'] as num).toInt();

    String resultBadge = '예정된 경기';
    if (widget.isCompleted) {
      if (myScore > oppScore) {
        resultBadge = '승리 · WIN';
      } else if (myScore < oppScore) {
        resultBadge = '패배 · LOSE';
      } else {
        resultBadge = '경기 완료';
      }
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom + 28,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: widget.isCompleted && myScore > oppScore
                        ? widget.limeColor
                        : forest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    resultBadge,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: widget.isCompleted && myScore > oppScore
                          ? forest
                          : Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                (widget.match['title'] ?? '').toString(),
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: forest, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              Card(
                color: widget.sandColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _infoRow(
                        Icons.schedule,
                        '일시',
                        '${widget.match['matchDate'] ?? ''}',
                      ),
                      const SizedBox(height: 8),
                      _infoRow(
                        Icons.sports_tennis,
                        '유형',
                        '${widget.match['matchType'] ?? ''}',
                      ),
                      const SizedBox(height: 8),
                      _infoRow(
                        Icons.stadium_outlined,
                        '장소',
                        '${widget.match['locationName'] ?? ''} (${widget.match['venueType'] ?? '체육관'})',
                      ),
                      if ((widget.match['locationAddress'] ?? '')
                          .toString()
                          .isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _infoRow(
                          Icons.place_outlined,
                          '주소',
                          '${widget.match['locationAddress']}',
                        ),
                      ],
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: forest,
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: forest.withValues(alpha: 0.3),
                          ),
                        ),
                        onPressed: _copyKakaoMapUrl,
                        icon: const Icon(Icons.map_outlined, size: 16),
                        label: const Text('카카오맵 링크 복사'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (widget.isCompleted) ...[
                Card(
                  color: widget.sandColor,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: forest.withValues(alpha: 0.25)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: 14,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '최종 스코어   나 ',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: forest,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: widget.limeColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$myScore  :  $oppScore',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: forest,
                            ),
                          ),
                        ),
                        Text(
                          '  상대',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: forest,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.match['canReview'] == true) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.limeColor,
                      foregroundColor: forest,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onReviewTap();
                    },
                    icon: const Icon(Icons.star_rate_rounded),
                    label: const Text(
                      '배드민턴장 별점·리뷰 남기기',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ],
              if (widget.match['status'] != 'COMPLETED') ...[
                Text(
                  '경기 결과(스코어) 기록하기',
                  style: TextStyle(fontWeight: FontWeight.w800, color: forest),
                ),
                ScorePhotoInput(
                  maxPairs: 1,
                  onRead: (pairs) {
                    final (my, opponent) = pairs.single;
                    _myScoreCtrl.text = '$my';
                    _oppScoreCtrl.text = '$opponent';
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _myScoreCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '내 점수',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        ':',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: forest,
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _oppScoreCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '상대 점수',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.limeColor,
                    foregroundColor: forest,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    final my = int.tryParse(_myScoreCtrl.text) ?? 0;
                    final opp = int.tryParse(_oppScoreCtrl.text) ?? 0;
                    final ok = await MatchApi.finishMatch(matchId, my, opp);
                    if (ok && context.mounted) {
                      Navigator.pop(context);
                      widget.onChanged();
                    }
                  },
                  child: const Text(
                    '스코어 저장하고 완료 처리',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
              if (widget.canAddToCalendar && widget.calendar != null)
                OutlinedButton.icon(
                  onPressed: _calendarBusy || _deleting
                      ? null
                      : () => _addToCalendar(matchId),
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('홈 달력에 추가'),
                ),
              if (widget.isHost)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: _deleting || _calendarBusy
                      ? null
                      : () => _delete(matchId),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('이 경기 삭제'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
