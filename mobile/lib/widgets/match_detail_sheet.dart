import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';
import '../services/match_score.dart';
import '../services/rally_calendar.dart';
import 'score_board.dart';

class MatchDetailSheet extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final Color sandColor;
  final dynamic match;
  final bool isCompleted;
  final bool isHost;
  final bool canAddToCalendar;
  final RallyCalendar? calendar;
  final String userId;
  final bool isParticipant;
  final VoidCallback onScoreTap;
  final VoidCallback onActivityTap;
  final VoidCallback onSelfReviewTap;
  final VoidCallback onReviewTap;

  /// 이 경기에 연결한 영상 분석을 엽니다. 참여자에게만 보입니다.
  final VoidCallback? onAnalysisTap;

  /// 이 장소의 리뷰와 공개 모임을 엽니다.
  final VoidCallback? onVenueTap;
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
    required this.userId,
    required this.isParticipant,
    required this.onScoreTap,
    required this.onActivityTap,
    required this.onSelfReviewTap,
    required this.onReviewTap,
    this.onAnalysisTap,
    this.onVenueTap,
    required this.onChanged,
  });

  @override
  State<MatchDetailSheet> createState() => _MatchDetailSheetState();
}

class _MatchDetailSheetState extends State<MatchDetailSheet> {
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
        content: const Text('점수와 함께 모든 참여자가 쓴 활동 기록과 리뷰도 삭제돼요.'),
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

  Widget _action(String label, IconData icon, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: widget.forestColor,
        backgroundColor: RallyDesign.raised,
        minimumSize: const Size(0, 46),
      ),
      onPressed: () {
        Navigator.pop(context);
        onTap();
      },
      icon: Icon(icon, size: 19),
      label: Text(
        label,
        style: const TextStyle(
          fontFamily: AppText.family,
          fontSize: AppText.itemSize,
          fontWeight: AppText.itemWeight,
        ),
      ),
    ),
  );

  Widget _infoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: RallyDesign.green),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.itemSize,
            fontWeight: AppText.itemWeight,
            color: RallyDesign.green,
          ),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(color: RallyDesign.text)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final forest = widget.forestColor;
    final score = MatchScore.fromMatch(widget.match);
    final labels = matchSideLabels(widget.match, widget.userId);
    // 보는 사람이 이겼으면 양수, 졌으면 음수. 어느 팀인지 모르면 0.
    final outcome =
        score.winner * -matchViewerSide(widget.match, widget.userId);
    final int matchId = (widget.match['id'] as num).toInt();

    String resultBadge = '예정된 경기';
    if (widget.isCompleted) {
      resultBadge = switch (outcome) {
        > 0 => '승리 · WIN',
        < 0 => '패배 · LOSE',
        _ => '경기 완료',
      };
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
                    color: widget.isCompleted && outcome > 0
                        ? widget.limeColor
                        : forest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    resultBadge,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.detailSize,
                      fontWeight: AppText.detailWeight,
                      color: widget.isCompleted && outcome > 0
                          ? forest
                          : Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                (widget.match['title'] ?? '').toString(),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontFamily: AppText.family,
                  fontSize: AppText.titleSize,
                  fontWeight: AppText.titleWeight,
                  color: RallyDesign.green,
                ),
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
                          backgroundColor: RallyDesign.raised,
                          side: BorderSide(
                            color: forest.withValues(alpha: 0.3),
                          ),
                        ),
                        onPressed: _copyKakaoMapUrl,
                        icon: const Icon(Icons.map_outlined, size: 16),
                        label: const Text('카카오맵 링크 복사'),
                      ),
                      if (widget.onVenueTap case final open?)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            open();
                          },
                          icon: const Icon(Icons.stadium_outlined, size: 16),
                          label: const Text('이 장소의 리뷰·모임 보기'),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (widget.isCompleted || !score.isEmpty) ...[
                ScoreBoard(score: score, labels: labels),
                if (score.sets.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      [
                        for (final (i, set) in score.sets.indexed)
                          '${i + 1}세트 ${set.$1}:${set.$2}',
                      ].join('  /  '),
                      textAlign: TextAlign.center,
                    ),
                  ),
                const SizedBox(height: 10),
              ],
              if (widget.isParticipant)
                _action(
                  widget.isCompleted ? '점수 수정하기' : '점수판 열기',
                  Icons.scoreboard_outlined,
                  widget.onScoreTap,
                ),
              if (widget.isParticipant)
                if (widget.onAnalysisTap case final open?)
                  _action('영상 분석', Icons.analytics_outlined, open),
              if (widget.isCompleted) ...[
                if (widget.isParticipant) ...[
                  _action(
                    widget.match['activityWritten'] == true
                        ? '활동 기록 보기·수정'
                        : '활동 쓰기',
                    Icons.edit_note,
                    widget.onActivityTap,
                  ),
                  _action(
                    widget.match['selfReviewed'] == true
                        ? '내 자기 리뷰 수정'
                        : '자기 리뷰 쓰기',
                    Icons.rate_review_outlined,
                    widget.onSelfReviewTap,
                  ),
                ],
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
                      style: TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.itemSize,
                        fontWeight: AppText.itemWeight,
                      ),
                    ),
                  ),
                ],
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
