import '../theme/app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../services/proximity/ble_service.dart';
import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_controller.dart';
import '../services/proximity/club_proximity_history.dart';
import 'club_proximity_feedback.dart';
import 'club_proximity_widgets.dart';
import 'group_widgets.dart';

class ClubProximityScreen extends StatefulWidget {
  final ClubProximityApi api;
  final String? clubName;
  const ClubProximityScreen({super.key, required this.api, this.clubName});

  @override
  State<ClubProximityScreen> createState() => _ClubProximityScreenState();
}

class _ClubProximityScreenState extends State<ClubProximityScreen> {
  late final ClubProximityController _activity;
  late final Listenable _changes;

  @override
  void initState() {
    super.initState();
    _activity = ClubProximityController.acquire(
      widget.api,
      clubName: widget.clubName,
    );
    _changes = Listenable.merge([
      _activity,
      ClubProximityController.activityChanges,
    ]);
  }

  @override
  void dispose() {
    _activity.releaseView();
    super.dispose();
  }

  String _duration(int ms) {
    final d = Duration(milliseconds: ms);
    if (d.inHours > 0) return '${d.inHours}시간 ${d.inMinutes % 60}분';
    if (d.inMinutes > 0) return '${d.inMinutes}분 ${d.inSeconds % 60}초';
    return '${d.inSeconds}초';
  }

  String? _readinessLabel(ClubBleReadiness readiness) => switch (readiness) {
    ClubBleReadiness.checking => '블루투스 상태 확인 중',
    ClubBleReadiness.ready => null,
    ClubBleReadiness.unsupported =>
      'Android 12 이상 및 BLE 송수신 지원 기기에서 사용할 수 있어요.',
    ClubBleReadiness.permissionRequired => '활동 시작 시 주변 기기 권한을 허용해 주세요.',
    ClubBleReadiness.permissionBlocked => '주변 기기 권한이 차단되었어요. 앱 설정에서 허용해 주세요.',
    ClubBleReadiness.bluetoothOff => '블루투스가 꺼져 있어요. 기기 설정에서 켜 주세요.',
    ClubBleReadiness.locationServicesOff => '기기의 위치 서비스 설정을 확인해 주세요.',
    ClubBleReadiness.unavailable => '블루투스 상태를 확인할 수 없어요. 다시 확인해 주세요.',
  };

  String? _endLabel(ClubActivityEndReason? reason) => switch (reason) {
    null => null,
    ClubActivityEndReason.manual => '활동을 종료했어요.',
    ClubActivityEndReason.background => '앱을 벗어나 활동이 자동 종료되었어요.',
    ClubActivityEndReason.expired => '최대 활동 시간에 도달해 자동 종료되었어요.',
    ClubActivityEndReason.accountChanged => '로그인 정보가 변경되어 활동이 종료되었어요.',
    ClubActivityEndReason.authorizationLost =>
      '회원 권한 또는 로그인 정보를 확인할 수 없어 활동이 종료되었어요.',
    ClubActivityEndReason.bluetoothUnavailable => '블루투스 상태가 변경되어 활동이 종료되었어요.',
    ClubActivityEndReason.scanFailed => '블루투스 탐색이 중단되어 활동이 종료되었어요.',
    ClubActivityEndReason.startInterrupted => '활동 시작이 중단되었어요. 다시 시작해 주세요.',
  };

  String _dayLabel(DateTime day) => '${day.year}년 ${day.month}월 ${day.day}일';
  DateTime get _today => DateUtils.dateOnly(DateTime.now());
  DateTime get _firstDay => DateTime(_today.year - 5);

  Future<void> _chooseDay() async {
    final today = _today;
    final first = _firstDay;
    final day = _activity.day;
    final selected = await showDatePicker(
      context: context,
      initialDate: day.isBefore(first)
          ? first
          : day.isAfter(today)
          ? today
          : day,
      firstDate: first,
      lastDate: today,
    );
    if (selected != null && mounted) await _activity.selectDay(selected);
  }

  void _showGuide() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('함께 운동하기 안내', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              const Text('같은 동호회의 동의한 회원이 각자 활동을 시작하면 근접 여부를 인식할 수 있어요.'),
              const SizedBox(height: 12),
              const Text(
                '최대 2시간 동안 작동하며 앱이 화면에 표시되는 동안에만 탐색해요. 앱을 벗어나면 자동 종료됩니다.',
              ),
              const SizedBox(height: 12),
              const Text(
                '탐색 원은 블루투스 작동 표시이며 회원의 위치나 정확한 거리를 나타내지 않아요. 서로의 관측 기록이 일치한 구간만 활동 이력에 남으며 실제 경기 시간이나 출석을 의미하지 않아요.',
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ClubProximityFeedback(
    api: widget.api,
    child: ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final a = _activity;
        return Scaffold(
          appBar: AppBar(
            title: const Text('함께 운동하기'),
            actions: [
              IconButton(
                tooltip: '이용 안내',
                onPressed: _showGuide,
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) => ListView(
                padding: EdgeInsets.fromLTRB(
                  constraints.maxWidth > 600
                      ? (constraints.maxWidth - 560) / 2
                      : 16,
                  12,
                  constraints.maxWidth > 600
                      ? (constraints.maxWidth - 560) / 2
                      : 16,
                  24,
                ),
                children: [
                  _hero(context, a),
                  _status(context, a),
                  _syncStatus(context, a),
                  const SizedBox(height: 24),
                  _history(context, a),
                ],
              ),
            ),
          ),
          bottomNavigationBar: _actionBar(context, a),
        );
      },
    ),
  );

  Widget _hero(BuildContext context, ClubProximityController a) {
    final active = a.phase == ClubActivityPhase.active;
    final title = a.clubName ?? widget.clubName;
    const muted = Color(0xffc8e2d3);
    return Container(
      decoration: BoxDecoration(
        color: proximityForest,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Text(
              title,
              style: const TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.itemSize,
                fontWeight: AppText.itemWeight,
                color: muted,
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                active ? Icons.bluetooth_searching : Icons.bluetooth,
                color: proximityLime,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  proximityPhaseLabel(a.phase),
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                    color: proximityLime,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClubProximityRadar(
            active: active,
            confirmed: a.confirmedCount > 0,
            checking: a.busy || a.checkingReadiness,
          ),
          const SizedBox(height: 12),
          Text(
            active
                ? (a.confirmedCount > 0
                      ? '동호회원과 근접 인식 중'
                      : a.verifyingPeer || a.candidateCount > 0
                      ? '주변 회원 확인 중'
                      : '주변 동호회원 탐색 중')
                : '주변 동호회원과 함께 활동해 보세요',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontFamily: AppText.family,
              fontSize: AppText.itemSize,
              fontWeight: AppText.itemWeight,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          if (active) ...[
            Text(
              proximityClock(a.elapsed),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontFamily: AppText.family,
                fontSize: AppText.subtitleSize,
                fontWeight: AppText.subtitleWeight,
                color: Colors.white,
              ),
            ),
            if (a.remaining case final remaining?)
              Text(
                '남은 활동 시간 ${proximityClock(remaining)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted),
              ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _metric(context, '현재 근접', a.confirmedCount)),
                const SizedBox(width: 10),
                Expanded(child: _metric(context, '확인 중', a.candidateCount)),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              '탐색 상태 표시 · 실제 위치나 거리가 아니에요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.detailSize,
                fontWeight: AppText.detailWeight,
                color: muted,
              ),
            ),
          ] else
            const Text(
              '동의한 같은 동호회 회원과 근접 활동을 기록해요. 최대 2시간, 앱을 벗어나면 자동 종료돼요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, height: 1.5),
            ),
        ],
      ),
    );
  }

  Widget _metric(BuildContext context, String label, int count) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
    decoration: BoxDecoration(
      color: const Color(0xff286448),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Text(
          '$count명',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontFamily: AppText.family,
            fontSize: AppText.subtitleSize,
            fontWeight: AppText.subtitleWeight,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xffd3ebdb)),
        ),
      ],
    ),
  );

  bool _needsSettings(ClubProximityController a) => const [
    ClubBleReadiness.permissionBlocked,
    ClubBleReadiness.bluetoothOff,
    ClubBleReadiness.locationServicesOff,
  ].contains(a.readiness);

  Widget _status(BuildContext context, ClubProximityController a) {
    final messages = <String>[
      if (!a.active) ...[
        ?_endLabel(a.endReason),
        ?_readinessLabel(a.readiness),
      ],
      if (a.anotherActivity) '다른 동호회 활동 또는 종료 처리가 진행 중이에요. 먼저 해당 활동을 종료해 주세요.',
      if (a.accessDenied) '현재 회원 권한을 확인해 주세요.',
      if (a.error != null) a.error!,
      if (a.connectionError != null) a.connectionError!,
    ];
    if (messages.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final hasError =
        a.error != null ||
        a.connectionError != null ||
        a.accessDenied ||
        a.cleanupPending;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    hasError ? Icons.warning_amber_rounded : Icons.info_outline,
                    color: hasError
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hasError ? '확인이 필요해요' : '활동 안내',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              for (final message in messages)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(message),
                ),
              if (!a.active &&
                  !a.busy &&
                  !a.accessDenied &&
                  !a.anotherActivity &&
                  _needsSettings(a))
                TextButton(
                  onPressed: a.checkingReadiness ? null : a.refreshReadiness,
                  child: const Text('블루투스 상태 다시 확인'),
                ),
              if (!a.active &&
                  a.readiness == ClubBleReadiness.unavailable &&
                  a.canStart)
                TextButton(
                  onPressed: a.refreshReadiness,
                  child: const Text('블루투스 상태 다시 확인'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionBar(BuildContext context, ClubProximityController a) {
    final String label;
    final VoidCallback? action;
    if (a.active || a.cleanupPending) {
      label = a.busy
          ? '활동 종료 처리 중'
          : a.cleanupPending
          ? '블루투스 종료 재시도'
          : '활동 종료';
      action = a.busy ? null : a.stop;
    } else if (a.busy ||
        a.phase == ClubActivityPhase.initializing ||
        a.checkingReadiness ||
        a.syncing) {
      label = '준비 또는 처리 중';
      action = null;
    } else if (a.accessDenied) {
      label = '회원 권한 다시 확인';
      action = a.loadingHistory ? null : a.refreshHistory;
    } else if (a.anotherActivity) {
      final owner = ClubProximityController.ownerForTransport(
        widget.api.transport,
      );
      label = owner == null ? '다른 활동 종료 대기 중' : '진행 중인 활동으로 이동';
      action = owner == null
          ? null
          : () => Navigator.of(context).pushReplacement<void, void>(
              MaterialPageRoute(
                builder: (_) => ClubProximityScreen(
                  api: owner.api,
                  clubName: owner.clubName,
                ),
              ),
            );
    } else if (!a.ready) {
      label = '활동 준비 재시도';
      action = a.retryInitialization;
    } else if (_needsSettings(a)) {
      label = '기기 설정 열기';
      action = a.openSettings;
    } else if (a.readiness == ClubBleReadiness.unsupported) {
      label = '지원하지 않는 기기';
      action = null;
    } else {
      label = '동의하고 활동 시작';
      action = a.canStart ? a.start : null;
    }
    return Material(
      elevation: 3,
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: action,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    backgroundColor: a.active
                        ? Theme.of(context).colorScheme.error
                        : proximityForest,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _syncStatus(BuildContext context, ClubProximityController a) {
    if (a.pending == 0 &&
        !a.syncing &&
        a.syncError == null &&
        a.rejected == 0 &&
        a.expired == 0 &&
        a.stopRejected == 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                a.syncing ? '기록 동기화 중' : '기록 저장 상태',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (a.pendingRecords > 0)
                Text('활동 기록 전송 대기 ${a.pendingRecords}개'),
              if (a.pendingStops > 0) Text('서버 활동 종료 요청 대기 ${a.pendingStops}개'),
              if (a.expired > 0)
                Text('제출 기한(관측 종료 후 10분) 내 저장을 확인하지 못한 관측 ${a.expired}개'),
              if (a.rejected > 0) Text('서버에서 수락하지 못한 관측 ${a.rejected}개'),
              if (a.stopRejected > 0)
                Text('서버 활동 종료 요청 미수락 ${a.stopRejected}개'),
              if (a.syncError != null)
                Text(
                  a.syncError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (a.pending > 0) const Text('같은 활동 계정으로 연결이 복구되면 다시 전송해요.'),
              Wrap(
                spacing: 8,
                children: [
                  if (a.ready && (a.pending > 0 || a.syncError != null))
                    TextButton(
                      onPressed: a.syncing || a.busy ? null : a.sync,
                      child: const Text('재시도'),
                    ),
                  if (a.expired + a.rejected + a.stopRejected > 0)
                    TextButton(
                      onPressed: a.syncing || a.busy
                          ? null
                          : a.acknowledgeOutcomes,
                      child: const Text('결과 안내 확인'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _history(BuildContext context, ClubProximityController a) {
    final theme = Theme.of(context);
    final day = a.day;
    final from = DateUtils.dateOnly(day).millisecondsSinceEpoch;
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
    final records =
        a.history
            .where(
              (r) =>
                  r.startedAtMs < to &&
                  r.endedAtMs > from &&
                  r.startedAtMs < r.endedAtMs,
            )
            .toList()
          ..sort((a, b) => b.startedAtMs.compareTo(a.startedAtMs));
    final today = DateUtils.isSameDay(day, _today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '함께 활동한 회원',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFamily: AppText.family,
                  fontSize: AppText.subtitleSize,
                  fontWeight: AppText.subtitleWeight,
                ),
              ),
            ),
            IconButton(
              tooltip: '이력 새로고침',
              onPressed: a.loadingHistory ? null : a.refreshHistory,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Row(
            children: [
              IconButton(
                tooltip: '이전 날짜',
                onPressed: a.loadingHistory || !day.isAfter(_firstDay)
                    ? null
                    : () => a.selectDay(
                        DateTime(day.year, day.month, day.day - 1),
                      ),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: TextButton(
                  onPressed: a.loadingHistory ? null : _chooseDay,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          today ? '오늘 · ${_dayLabel(day)}' : _dayLabel(day),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: '다음 날짜',
                onPressed: a.loadingHistory || !day.isBefore(_today)
                    ? null
                    : () => a.selectDay(
                        DateTime(day.year, day.month, day.day + 1),
                      ),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        if (!today)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: a.loadingHistory ? null : () => a.selectDay(_today),
              child: const Text('오늘로 이동'),
            ),
          ),
        if (a.loadingHistory)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          ),
        if (a.historyError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              a.historyError!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        if (a.matchedObservations != null &&
            a.unmatchedObservations != null) ...[
          if (a.historyError != null) const Text('아래는 마지막 조회 결과예요.'),
          Text(
            '공동 기록 확인 ${summaries.length}명',
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: AppText.family,
              fontSize: AppText.subtitleSize,
              fontWeight: AppText.subtitleWeight,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '제출한 관측: 일치 ${a.matchedObservations}개 · 미확정 ${a.unmatchedObservations}개',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
        ],
        if (summaries.isEmpty && !a.loadingHistory && a.historyError == null)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    Icons.history,
                    size: 34,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '선택한 날짜에 공동 활동 기록이 없어요.',
                    textAlign: TextAlign.center,
                  ),
                  if (a.active && today)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '근접 인식이 끝나고 서로의 관측이 일치하면 기록에 표시돼요.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
        for (final person in summaries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CircleAvatar(child: Icon(Icons.person_outline)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            person.peer,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFamily: AppText.family,
                              fontSize: AppText.itemSize,
                              fontWeight: AppText.itemWeight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '공통 근접 구간 ${person.intervals}회 · ${_duration(person.durationMs)}',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (records.isNotEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: ExpansionTile(
              title: const Text('세부 활동 이력'),
              children: [
                for (final record in records)
                  Builder(
                    builder: (context) {
                      final start = record.startedAtMs < from
                          ? from
                          : record.startedAtMs;
                      final end = record.endedAtMs > to ? to : record.endedAtMs;
                      String clock(int ms) =>
                          groupTime(DateTime.fromMillisecondsSinceEpoch(ms));
                      return ListTile(
                        title: Text(record.peerName),
                        subtitle: Text(
                          '${clock(start)} – ${end == to ? "자정" : clock(end)} · ${_duration(end - start)}',
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          '서로의 관측이 일치한 시간만 집계해요. 실제 경기 시간이나 출석을 의미하지 않아요.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
