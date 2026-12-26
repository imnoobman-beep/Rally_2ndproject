import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/activity_link_api.dart';
import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/group_venue.dart';
import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_history.dart';
import '../services/recruitment_api.dart';
import 'activity_links_section.dart';
import 'club_checkin_screen.dart';
import 'club_editor.dart';
import 'club_finance_screen.dart';
import 'club_proximity_screen.dart';
import 'group_venue_field.dart';
import 'group_widgets.dart';
import 'joint_activity_section.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

String clubEventTime(BuildContext context, ClubEvent event) =>
    '${groupDate(context, event.startsAt)}${event.endsAt == null ? ' · 종료 시각 미등록' : ' ~ ${DateUtils.isSameDay(event.startsAt, event.endsAt) ? groupTime(event.endsAt!) : groupDate(context, event.endsAt!)}'}';

String clubEventCount(ClubEvent event) =>
    '${event.attendees}${event.capacity == null ? '' : '/${event.capacity}'}명 참석${event.waitlist > 0 ? ' · 대기 ${event.waitlist}명' : ''}';

String clubEventAttendance(ClubEvent e, DateTime now) {
  if (e.cancelled) return '취소된 일정';
  if (e.guest) return '게스트 참가 확정';
  if (e.attending) return '참석 신청 완료';
  if (!e.startsAt.isAfter(now)) return '참석 신청 종료';
  if (e.waiting) return '대기 ${e.waitingPosition}번째';
  if (!e.deadline.isAfter(now)) return '신청 마감';
  if (e.capacity != null && e.attendees >= e.capacity!) return '정원 마감';
  return '참석 신청 가능';
}

class ClubEventDetailScreen extends StatefulWidget {
  const ClubEventDetailScreen({
    super.key,
    required this.api,
    required this.eventId,
    this.recruitmentApi,
    this.club,
    this.clubName,
  });
  final ClubCommunityApi api;
  final int eventId;
  final RecruitmentApi? recruitmentApi;
  final Club? club;
  final String? clubName;

  @override
  State<ClubEventDetailScreen> createState() => _ClubEventDetailScreenState();
}

class _ClubEventDetailScreenState extends State<ClubEventDetailScreen> {
  late Future<ClubCommunity> _data = widget.api.view()..ignore();
  bool _busy = false;
  String? _error;

  void _reload() => setState(() {
    _data = widget.api.view()..ignore();
    _error = null;
  });

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    if (mounted) _reload();
  }

  Future<void> _change(Future<ClubCommunity> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await action();
      if (mounted) {
        setState(() {
          _data = Future.value(next);
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          if (error.isAuthorizationFailure) _data = widget.api.view()..ignore();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(ClubEvent event) async {
    await _open(
      ClubEditor(
        entry: ClubEntry.event,
        event: event,
        club: widget.club,
        venueSearch: GroupVenueSearch(
          client: widget.api.transport.client,
          baseUrl: widget.api.transport.baseUrl,
        ),
        save: (values) async {
          await widget.api.editEvent(event.id, values);
        },
      ),
    );
  }

  Future<void> _cancel(ClubEvent event) async {
    final confirm = await confirmGroupAction(
      context,
      '이 일정을 취소할까요?',
      '일정 취소',
      detail: '연결된 게스트 모집과 참가 신청도 취소됩니다.',
    );
    if (mounted && confirm) {
      await _change(() => widget.api.cancelEvent(event.id));
    }
  }

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      title: const Text('일정 상세'),
      actions: [
        IconButton(
          tooltip: '일정 새로고침',
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: GroupLoad(
        future: _data,
        retry: _reload,
        builder: (data) {
          final event = data.events
              .where((e) => e.id == widget.eventId)
              .firstOrNull;
          if (!data.canEnter || event == null) {
            return GroupEmpty(
              !data.canEnter ? '동호회 회원만 일정을 확인할 수 있습니다.' : '일정을 찾을 수 없습니다.',
            );
          }
          final now = DateTime.now();
          final status = event.statusAt(now);
          final manager = data.canManage;
          final owner = data.canOwn;
          final upcoming = status == ClubEventStatus.upcoming;
          final commenced = !event.cancelled && !upcoming;
          final android =
              !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
          final proximity = ClubProximityApi(
            widget.api.transport,
            widget.api.clubId,
          );
          final postId = event.guestRecruitmentId;
          return ListView(
            shrinkWrap: isInGlassPopup(context),
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '${event.type.label} · ${status.label}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              Text(
                event.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (widget.clubName ?? widget.club?.name case final name?)
                Text(name),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('모임 일시'),
                      Text(clubEventTime(context, event)),
                      const Divider(),
                      const Text('장소'),
                      Text(event.venue),
                      if (event.venueInfo case final venue?)
                        GroupVenueLink(
                          venue: venue,
                          api: widget.recruitmentApi,
                        ),
                      const Divider(),
                      Text('신청 마감 ${groupDate(context, event.deadline)}'),
                      Text('${clubEventCount(event)} · ${groupFee(event.fee)}'),
                      Text(clubEventAttendance(event, now)),
                    ],
                  ),
                ),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (status == ClubEventStatus.inProgress &&
                  android &&
                  (owner || event.attending))
                FilledButton.icon(
                  icon: const Icon(Icons.bluetooth_searching),
                  onPressed: () => _open(
                    ClubProximityScreen(
                      api: proximity,
                      clubName: widget.clubName ?? widget.club?.name,
                    ),
                  ),
                  label: const Text('함께 운동하기'),
                ),
              if (commenced && (manager || event.attending))
                OutlinedButton(
                  onPressed: () => _open(
                    ClubCheckInScreen(
                      api: widget.api,
                      eventId: event.id,
                      title: event.title,
                      manager: manager,
                    ),
                  ),
                  child: Text(manager ? '출석 관리' : '내 출석'),
                ),
              if (event.canChangeAttendance(now))
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _change(
                          () => widget.api.attend(event.id, !event.attending),
                        ),
                  child: Text(event.attending ? '참석 취소' : '참석 신청'),
                ),
              if (event.canChangeWaiting(now)) ...[
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _change(
                          () => widget.api.waitFor(event.id, !event.waiting),
                        ),
                  child: Text(event.waiting ? '대기 취소' : '대기 신청'),
                ),
                const Text('신청 마감 전에 자리가 나면 순서대로 참석이 확정되고 알림이 옵니다.'),
              ],
              if (manager && upcoming) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed:
                          _busy ||
                              postId != null ||
                              event.type == ClubEventType.exchange
                          ? null
                          : () => _edit(event),
                      child: const Text('일정 수정'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _cancel(event),
                      child: const Text('일정 취소'),
                    ),
                  ],
                ),
                if (postId != null)
                  const Text('연결된 게스트 모집이 있는 일정은 수정할 수 없습니다.'),
              ],
              if (owner &&
                  widget.recruitmentApi != null &&
                  (postId != null ||
                      (widget.club != null &&
                          upcoming &&
                          event.deadline.isAfter(now))))
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _open(
                          postId == null
                              ? RecruitmentForm(
                                  api: widget.recruitmentApi!,
                                  club: widget.club,
                                  event: event,
                                )
                              : RecruitmentActivityScreen(
                                  api: widget.recruitmentApi!,
                                  id: postId,
                                ),
                        ),
                  child: Text(postId == null ? '게스트 모집' : '게스트 모집 관리'),
                ),
              const SizedBox(height: 16),
              Text(
                '참가자 ${event.participants.length}명',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (event.participants.isEmpty) const Text('확정된 참가자가 없습니다.'),
              if (event.participants.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final person in event.participants) GroupTag(person),
                    ],
                  ),
                ),
              if (commenced)
                EventJointRecords(
                  key: ValueKey(data),
                  transport: widget.api.transport,
                  eventId: event.id,
                ),
              if (commenced)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _open(
                      ClubActivityDayScreen(
                        api: proximity,
                        initialDay: event.startsAt,
                      ),
                    ),
                    child: const Text('이날의 근접 기록 전체 보기'),
                  ),
                ),
              ActivityLinksSection(
                key: ValueKey((data, event.id)),
                transport: widget.api.transport,
                target: ActivityTarget.event,
                id: event.id,
                plan: ActivityPlan(
                  title: event.title,
                  startsAt: event.startsAt,
                  endsAt: event.endsAt,
                  place: event.venue,
                  venue: event.venueInfo,
                ),
              ),
              const SizedBox(height: 16),
              if (commenced && owner)
                OutlinedButton(
                  onPressed: () => _open(
                    ClubFinanceScreen(
                      transport: widget.api.transport,
                      clubId: widget.api.clubId,
                      eventId: event.id,
                    ),
                  ),
                  child: const Text('비용 분담'),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// Read-only day history, available without initializing the BLE radio.
class ClubActivityDayScreen extends StatefulWidget {
  const ClubActivityDayScreen({
    super.key,
    required this.api,
    required this.initialDay,
  });
  final ClubProximityApi api;
  final DateTime initialDay;
  @override
  State<ClubActivityDayScreen> createState() => _ClubActivityDayScreenState();
}

class _ClubActivityDayScreenState extends State<ClubActivityDayScreen> {
  late DateTime _day = DateUtils.dateOnly(widget.initialDay);
  late Future<ClubProximityDayHistory> _data = widget.api.dayHistory(_day)
    ..ignore();

  void _select(DateTime day) => setState(() {
    _day = DateUtils.dateOnly(day);
    _data = widget.api.dayHistory(_day)..ignore();
  });

  String _duration(int ms) {
    final d = Duration(milliseconds: ms);
    return '${d.inHours > 0 ? '${d.inHours}시간 ' : ''}${d.inMinutes % 60}분 ${d.inSeconds % 60}초';
  }

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      title: const Text('공동 활동 이력'),
      actions: [
        IconButton(
          tooltip: '이력 새로고침',
          onPressed: () => _select(_day),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        shrinkWrap: isInGlassPopup(context),
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: '이전 날짜',
                onPressed: () =>
                    _select(DateTime(_day.year, _day.month, _day.day - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_day.year}년 ${_day.month}월 ${_day.day}일',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                tooltip: '다음 날짜',
                onPressed:
                    DateUtils.isSameDay(_day, DateTime.now()) ||
                        _day.isAfter(DateTime.now())
                    ? null
                    : () => _select(
                        DateTime(_day.year, _day.month, _day.day + 1),
                      ),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const Text('선택한 날짜의 동호회 공동 활동 기록입니다. 일정별 출석 또는 경기 시간과 별개입니다.'),
          const SizedBox(height: 12),
          GroupLoad(
            future: _data,
            retry: () => _select(_day),
            builder: (history) {
              final from = _day.millisecondsSinceEpoch;
              final to = DateTime(
                _day.year,
                _day.month,
                _day.day + 1,
              ).millisecondsSinceEpoch;
              final summary = summarizeClubActivity(
                history.records.map(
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
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '공동 기록 확인 ${summary.length}명',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (history.unmatchedObservations > 0)
                    Text(
                      '상대 기록과 맞지 않아 제외한 인식 ${history.unmatchedObservations}건',
                    ),
                  if (summary.isEmpty) const GroupEmpty('공동 활동 기록이 없습니다.'),
                  for (final member in summary)
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(member.peer),
                        subtitle: Text(
                          '공통 근접 구간 ${member.intervals}회 · ${_duration(member.durationMs)}',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
