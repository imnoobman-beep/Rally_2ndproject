import 'package:material_ui/material_ui.dart';

import '../services/proximity/ble_service.dart';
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

  String _phaseLabel(ClubProximityController a) => switch (a.phase) {
    ClubActivityPhase.initializing => '활동 준비 중',
    ClubActivityPhase.idle => '활동 기록 중지',
    ClubActivityPhase.starting => '활동 시작 준비 중',
    ClubActivityPhase.active => '활동 기록 중',
    ClubActivityPhase.stopping => '활동 종료 처리 중',
    ClubActivityPhase.cleanupRequired => '블루투스 종료 확인 필요',
  };

  String? _readinessLabel(ClubBleReadiness readiness) => switch (readiness) {
    ClubBleReadiness.checking => '블루투스 상태 확인 중',
    ClubBleReadiness.ready => null,
    ClubBleReadiness.unsupported =>
      'Android 12 이상 및 BLE 송수신을 지원하는 기기에서 사용할 수 있습니다.',
    ClubBleReadiness.permissionRequired => '활동을 시작하려면 주변 기기 권한을 허용해 주세요.',
    ClubBleReadiness.permissionBlocked => '주변 기기 권한이 차단되었습니다. 앱 설정에서 허용해 주세요.',
    ClubBleReadiness.bluetoothOff => '블루투스가 꺼져 있습니다. 설정에서 켜 주세요.',
    ClubBleReadiness.locationServicesOff => '기기의 위치 서비스 설정을 확인해 주세요.',
    ClubBleReadiness.unavailable => '블루투스 상태를 확인할 수 없습니다. 다시 확인해 주세요.',
  };

  String? _endLabel(ClubActivityEndReason? reason) => switch (reason) {
    null => null,
    ClubActivityEndReason.manual => '활동을 종료했습니다.',
    ClubActivityEndReason.background => '앱이 화면을 벗어나 활동이 자동 종료되었습니다.',
    ClubActivityEndReason.expired => '참여 가능 시간이 끝나 활동이 종료되었습니다.',
    ClubActivityEndReason.accountChanged => '로그인 계정이 변경되어 활동이 종료되었습니다.',
    ClubActivityEndReason.authorizationLost =>
      '회원 또는 로그인 권한을 확인할 수 없어 활동이 종료되었습니다.',
    ClubActivityEndReason.bluetoothUnavailable =>
      '블루투스 사용 상태가 변경되어 활동이 종료되었습니다.',
    ClubActivityEndReason.scanFailed => '블루투스 탐색이 중단되어 활동이 종료되었습니다.',
    ClubActivityEndReason.startInterrupted => '시작 준비가 중단되었습니다. 다시 시작해 주세요.',
  };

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
  Widget build(BuildContext context) =>
      ClubProximityFeedback(api: widget.api, child: _buildActivity(context));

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
          (r) => ClubActivityInterval(
            r.peerName,
            r.startedAtMs,
            r.endedAtMs,
            peerKey: r.peerKey,
          ),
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
                              _phaseLabel(a),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (a.active) ...[
                        Text(
                          a.confirmedCount == 0
                              ? (a.verifyingPeer
                                    ? '주변 회원의 참여 여부를 확인하고 있어요.'
                                    : '주변 동호회 회원을 찾고 있어요.')
                              : '동호회원과 근접 활동을 인식하고 있어요.',
                        ),
                        Text('활동 경과: ${_duration(a.elapsed.inMilliseconds)}'),
                        if (a.remaining case final remaining?)
                          Text(
                            '남은 참여 시간: ${_duration(remaining.inMilliseconds)}',
                          ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _metric(
                                context,
                                '근접 확인',
                                a.confirmedCount,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _metric(context, '확인 중', a.candidateCount),
                            ),
                          ],
                        ),
                      ] else
                        const Text('참여에 동의한 같은 동호회 회원과의 근접 활동을 기록합니다.'),
                      if (_endLabel(a.endReason) case final label?
                          when !a.active)
                        Text(label),
                      if (_readinessLabel(a.readiness) case final label?
                          when !a.active)
                        Text(label),
                      if (!a.active &&
                          !a.busy &&
                          [
                            ClubBleReadiness.permissionBlocked,
                            ClubBleReadiness.bluetoothOff,
                            ClubBleReadiness.locationServicesOff,
                          ].contains(a.readiness))
                        OutlinedButton(
                          onPressed: a.openSettings,
                          child: const Text('설정 열기'),
                        ),
                      if (!a.active &&
                          !a.busy &&
                          a.readiness != ClubBleReadiness.ready &&
                          a.readiness != ClubBleReadiness.unsupported &&
                          a.readiness != ClubBleReadiness.permissionRequired)
                        TextButton(
                          onPressed: a.checkingReadiness
                              ? null
                              : a.refreshReadiness,
                          child: const Text('블루투스 상태 다시 확인'),
                        ),
                      if (a.accessDenied)
                        TextButton(
                          onPressed: a.loadingHistory ? null : a.refreshHistory,
                          child: const Text('회원 권한 다시 확인'),
                        ),
                      if (a.expiresAt != null)
                        Text('활동 종료 예정: ${groupDate(context, a.expiresAt!)}'),
                      const SizedBox(height: 12),
                      const Text(
                        '최대 2시간 · 앱이 화면에 표시되는 동안 기록합니다. 근접 화면을 나가도 계속되며 앱을 백그라운드로 보내면 중지합니다.',
                      ),
                      if (a.anotherActivity)
                        const Text(
                          '다른 동호회에서 활동 또는 종료 처리를 진행하고 있습니다. 먼저 해당 활동을 종료하세요.',
                        ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: a.active || a.cleanupPending
                            ? (a.busy ? null : a.stop)
                            : (!a.ready &&
                                      a.phase != ClubActivityPhase.initializing
                                  ? a.retryInitialization
                                  : (a.canStart ? a.start : null)),
                        child: Text(
                          a.cleanupPending
                              ? 'BLE 종료 재시도'
                              : (a.active
                                    ? '활동 종료'
                                    : (!a.ready &&
                                              a.phase !=
                                                  ClubActivityPhase.initializing
                                          ? '활동 준비 재시도'
                                          : (a.busy ||
                                                    a.phase ==
                                                        ClubActivityPhase
                                                            .initializing ||
                                                    a.checkingReadiness
                                                ? '준비 또는 처리 중'
                                                : '동의하고 활동 시작'))),
                        ),
                      ),
                      if (a.error != null)
                        Text(a.error!, style: TextStyle(color: colors.error)),
                      if (a.connectionError != null)
                        Text(
                          a.connectionError!,
                          style: TextStyle(color: colors.error),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (a.pending > 0 ||
                  a.syncing ||
                  a.syncError != null ||
                  a.rejected > 0 ||
                  a.expired > 0 ||
                  a.stopRejected > 0)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.syncing ? '기록 동기화 중' : '기록 전송 상태',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (a.pendingRecords > 0)
                          Text('활동 기록 전송 대기 ${a.pendingRecords}건'),
                        if (a.pendingStops > 0)
                          Text('서버 활동 종료 요청 대기 ${a.pendingStops}건'),
                        if (a.expired > 0)
                          Text(
                            '전송 기한(근접 구간 종료 후 10분) 내 저장을 확인하지 못한 관측 ${a.expired}건',
                          ),
                        if (a.rejected > 0)
                          Text('서버에서 전송을 거절한 관측 ${a.rejected}건'),
                        if (a.stopRejected > 0)
                          Text('서버 활동 종료 요청 거절 ${a.stopRejected}건'),
                        if (a.syncError != null)
                          Text(
                            a.syncError!,
                            style: TextStyle(color: colors.error),
                          ),
                        if (a.pending > 0)
                          const Text('앱이 활성 상태이고 서버 연결이 복구되면 다시 전송합니다.'),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (a.ready &&
                                (a.pending > 0 || a.syncError != null))
                              TextButton(
                                onPressed: a.syncing || a.busy ? null : a.sync,
                                child: const Text('재시도'),
                              ),
                            if (a.expired + a.rejected + a.stopRejected > 0)
                              TextButton(
                                onPressed: a.syncing || a.busy
                                    ? null
                                    : a.acknowledgeOutcomes,
                                child: const Text('실패 안내 확인'),
                              ),
                          ],
                        ),
                      ],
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
              if (a.matchedObservations != null &&
                  a.unmatchedObservations != null) ...[
                if (a.historyError != null) const Text('아래는 마지막으로 조회한 기록입니다.'),
                Text(
                  '선택 날짜와 겹치는 제출 관측: 매칭 ${a.matchedObservations}건 · 미확정 ${a.unmatchedObservations}건',
                ),
                const Text('근접 인식 완료 후 구간이 종료되어 양쪽 관측이 겹치는 경우만 공동 활동으로 저장됩니다.'),
              ],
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
