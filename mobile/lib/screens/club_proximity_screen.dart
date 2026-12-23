import 'package:material_ui/material_ui.dart';

import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_controller.dart';
import '../services/proximity/club_proximity_history.dart';
import 'club_proximity_feedback.dart';
import 'group_widgets.dart';

class ClubProximityScreen extends StatefulWidget {
  final ClubProximityApi api;
  const ClubProximityScreen({super.key, required this.api});

  @override
  State<ClubProximityScreen> createState() => _ClubProximityScreenState();
}

class _ClubProximityScreenState extends State<ClubProximityScreen> {
  late final ClubProximityController _activity;

  @override
  void initState() {
    super.initState();
    _activity = ClubProximityController.acquire(widget.api);
  }

  @override
  void dispose() {
    // Leaving this route only detaches its UI. The active service remains.
    _activity.releaseView();
    super.dispose();
  }

  String _duration(int ms) {
    final d = Duration(milliseconds: ms);
    if (d.inHours > 0) return '${d.inHours}시간 ${d.inMinutes % 60}분';
    if (d.inMinutes > 0) return '${d.inMinutes}분 ${d.inSeconds % 60}초';
    return '${d.inSeconds}초';
  }

  Widget _metric(BuildContext context, String label, int count) {
    final colors = Theme.of(context).colorScheme;
    final typography = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Text('$count명', style: typography.headlineSmall),
            const SizedBox(height: 4),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseDay() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _activity.day,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (selected != null && mounted) await _activity.selectDay(selected);
  }

  @override
  Widget build(BuildContext context) => ClubProximityFeedback(
    api: widget.api,
    child: _buildActivity(context),
  );

  Widget _buildActivity(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      _activity,
      ClubProximityController.activityChanges,
    ]),
    builder: (context, _) {
      final a = _activity;
      final day = a.day;
      final from = DateTime(
        day.year,
        day.month,
        day.day,
      ).millisecondsSinceEpoch;
      final to = DateTime(
        day.year,
        day.month,
        day.day + 1,
      ).millisecondsSinceEpoch;
      final summaries = summarizeClubActivity(
        a.history.map(
          (r) => ClubActivityInterval(r.peerName, r.startedAtMs, r.endedAtMs),
        ),
        from,
        to,
      );
      final colors = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(title: const Text('함께 운동하기')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                color: a.active ? colors.primaryContainer : null,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            a.active
                                ? Icons.bluetooth_searching
                                : Icons.bluetooth,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              a.cleanupPending
                                  ? '활동 종료 확인 필요'
                                  : (a.active ? '활동 기록 중' : '활동 기록 중지'),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (a.active) ...[
                        Text(
                          a.confirmedCount == 0
                              ? '주변 동호회 회원을 찾고 있어요.'
                              : '동호회원과 근접 활동을 인식하고 있어요.',
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _metric(
                                context, '근접 확인', a.confirmedCount,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _metric(
                                context, '확인 중', a.candidateCount,
                              ),
                            ),
                          ],
                        ),
                      ] else
                        const Text(
                          '참여에 동의한 같은 동호회 회원과의 근접 활동을 기록합니다.',
                        ),
                      if (a.expiresAt != null)
                        Text('활동 종료 예정: ${groupDate(context, a.expiresAt!)}'),
                      const SizedBox(height: 12),
                      const Text(
                        '최대 2시간 · 앱이 화면에 표시되는 동안 기록합니다. 근접 화면을 나가도 계속되며 앱을 백그라운드로 보내면 중지합니다.',
                      ),
                      if (a.anotherActivity)
                        const Text('다른 동호회에서 활동 중입니다. 해당 활동을 종료한 뒤 시작하세요.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: a.active || a.cleanupPending
                            ? (a.busy ? null : a.stop)
                            : (a.canStart ? a.start : null),
                        child: Text(
                          a.cleanupPending
                              ? 'BLE 종료 재시도'
                              : (a.active
                                    ? '활동 종료'
                                    : (a.busy ? '처리 중' : '동의하고 활동 시작')),
                        ),
                      ),
                      if (a.error != null)
                        Text(a.error!, style: TextStyle(color: colors.error)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (a.pending > 0 ||
                  a.syncing ||
                  a.syncError != null ||
                  a.rejected > 0)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.sync),
                    title: Text(a.syncing ? '기록 동기화 중' : '전송 대기 ${a.pending}건'),
                    subtitle: Text(
                      a.syncError ??
                          (a.rejected > 0
                              ? '유효하지 않아 저장되지 않은 기록 ${a.rejected}건'
                              : '서버 연결 복구 시 다시 전송합니다.'),
                    ),
                    trailing: TextButton(
                      onPressed: a.syncing || a.busy || !a.ready
                          ? null
                          : a.sync,
                      child: const Text('재시도'),
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '함께 활동한 회원 (기록)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '이력 새로고침',
                    onPressed: a.loadingHistory ? null : a.refreshHistory,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: a.loadingHistory ? null : _chooseDay,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  MaterialLocalizations.of(context).formatFullDate(day),
                ),
              ),
              if (a.loadingHistory) const LinearProgressIndicator(),
              if (a.historyError != null)
                Text(a.historyError!, style: TextStyle(color: colors.error)),
              if (summaries.isEmpty &&
                  !a.loadingHistory &&
                  a.historyError == null)
                const GroupEmpty('선택한 날짜의 공동 활동 기록이 없습니다.'),
              for (final person in summaries)
                ListTile(
                  leading: CircleAvatar(
                    child: const Icon(Icons.person_outline),
                  ),
                  title: Text(person.peer),
                  subtitle: Text('공통 근접 구간 ${person.intervals}회'),
                  trailing: Text(
                    _duration(person.durationMs),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              if (a.history.isNotEmpty) ...[
                const Divider(),
                ExpansionTile(
                  title: const Text('상세 활동 이력'),
                  children: [
                    for (final record in a.history)
                      ListTile(
                        title: Text(record.peerName),
                        subtitle: Text(
                          groupDate(
                            context,
                            DateTime.fromMillisecondsSinceEpoch(
                              record.startedAtMs < from
                                  ? from
                                  : record.startedAtMs,
                            ),
                          ),
                        ),
                        trailing: Text(
                          _duration(
                            (record.endedAtMs > to ? to : record.endedAtMs) -
                                (record.startedAtMs < from
                                    ? from
                                    : record.startedAtMs),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '공동 근접 시간은 상호 관측을 기준으로 집계하며, 실제 경기나 공식 출석을 의미하지 않습니다.',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
