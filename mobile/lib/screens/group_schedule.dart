import 'package:material_ui/material_ui.dart';

import '../services/activity_link_api.dart';
import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/match_api.dart';
import '../services/match_score.dart';
import '../services/rally_calendar.dart';
import '../services/recruitment_api.dart';
import '../widgets/glass_popup.dart';
import '../widgets/home_calendar.dart';
import '../widgets/login_prompt.dart';
import 'club_event_detail.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';

String groupEventDetails(BuildContext context, MyClubEvent item) {
  final event = item.event;
  return '${item.clubName} · ${groupDate(context, event.startsAt)}'
      '${event.endsAt == null ? '' : ' ~ ${DateUtils.isSameDay(event.startsAt, event.endsAt) ? groupTime(event.endsAt!) : groupDate(context, event.endsAt!)}'}'
      ' · ${event.venue}\n마감 ${groupDate(context, event.deadline)}'
      ' · ${event.statusAt(DateTime.now()).label}${event.guest
          ? ' · 게스트'
          : event.attending
          ? ''
          : ' · 내 참가 신청 없음'}';
}

String groupPostDetails(BuildContext context, RecruitmentActivity item) =>
    '${groupDate(context, item.post.startsAt)} · ${item.post.location}\n'
    '마감 ${groupDate(context, item.post.deadline)} · ${item.post.type.label} · ${item.post.type == RecruitmentType.member && item.myStatus == ApplicationStatus.approved ? '가입 승인' : item.myStatus?.label ?? item.post.state.label}';

/// 게스트는 동호회 회원이 아니므로 일정 대신 신청한 모집 글을 엽니다.
Widget groupEventPage(RecruitmentApi api, MyClubEvent item, {Club? club}) =>
    item.event.guest && item.event.guestRecruitmentId != null
    ? RecruitmentActivityScreen(api: api, id: item.event.guestRecruitmentId!)
    : ClubEventDetailScreen(
        api: ClubCommunityApi(api.transport, item.clubId),
        eventId: item.event.id,
        recruitmentApi: api,
        clubName: item.clubName,
        club: club,
      );

typedef GroupSchedule = Map<String, ({CalendarEntry entry, Widget page})>;

/// 동호회 일정과 모집을 달력 항목으로 바꿉니다. 일정에 연결된 게스트 모집은 한 번만 표시합니다.
GroupSchedule groupSchedule(
  BuildContext context,
  RecruitmentApi api,
  Iterable<MyClubEvent> events,
  Iterable<RecruitmentActivity> posts, {
  List<Club> clubs = const [],
}) {
  final shown = {for (final item in events) item.event.guestRecruitmentId};
  return {
    for (final item in events)
      'club-event:${item.event.id}': (
        entry: CalendarEntry(
          id: 'club-event:${item.event.id}',
          kind: CalendarKind.group,
          day: item.event.startsAt.toLocal(),
          title: item.event.title,
          details: groupEventDetails(context, item),
        ),
        page: groupEventPage(
          api,
          item,
          club: clubs.where((club) => club.id == item.clubId).firstOrNull,
        ),
      ),
    for (final item in posts)
      if (item.post.type != RecruitmentType.member &&
          !shown.contains(item.post.id))
        'recruitment:${item.post.id}': (
          entry: CalendarEntry(
            id: 'recruitment:${item.post.id}',
            kind: CalendarKind.group,
            day: item.post.startsAt.toLocal(),
            title: item.post.title,
            details: groupPostDetails(context, item),
          ),
          page: RecruitmentActivityScreen(api: api, id: item.post.id),
        ),
  };
}

/// 읽지 못한 목록은 null입니다.
typedef _Confirmed = ({
  List<MyClubEvent>? events,
  List<RecruitmentActivity>? posts,
  List<MatchLink>? matches,
  List<Club>? clubs,
  Set<String> cancelled,
});

/// 홈 달력에 참가가 확정된 모임을 함께 보여 줍니다.
/// 모임은 기기에 저장하지 않고 열 때마다 서버에서 읽어 변경과 취소가 바로 반영됩니다.
class GroupCalendarPanel extends StatefulWidget {
  const GroupCalendarPanel({
    super.key,
    required this.calendar,
    this.api = const RecruitmentApi(),
  });
  final RallyCalendar calendar;
  final RecruitmentApi api;

  @override
  State<GroupCalendarPanel> createState() => _GroupCalendarPanelState();
}

class _GroupCalendarPanelState extends State<GroupCalendarPanel> {
  late final AppLifecycleListener _lifecycle;
  _Confirmed? _confirmed;
  bool _signedOut = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _load);
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // 비회원은 서버에 모임이 없습니다.
    if (widget.calendar.practiceMemberId.isEmpty) return;
    final request = ++_request;
    final clubApi = ClubApi(widget.api.transport);
    var signedOut = false;
    Future<T?> read<T>(Future<T> source) async {
      try {
        return await source;
      } on GroupRequestException catch (error) {
        if (error.statusCode == 401) signedOut = true;
        return null;
      }
    }

    final (events, posts, matches, clubs, cancelled) = await (
      read(clubApi.myEvents()),
      read(widget.api.mine()),
      read(ActivityLinkApi(widget.api.transport).myMatches()),
      read(clubApi.mine()),
      _cancelledMatches(),
    ).wait;
    if (!mounted || request != _request) return;
    setState(() {
      // 다시 읽지 못하면 취소된 일정이 남지 않도록 이전 내용도 지웁니다.
      _signedOut = signedOut;
      _confirmed = (
        events: events
            ?.where(
              (item) =>
                  !item.event.cancelled &&
                  (item.event.attending || item.event.guest),
            )
            .toList(),
        posts: posts
            ?.where(
              (item) =>
                  (item.owner || item.myStatus == ApplicationStatus.approved) &&
                  item.post.eventId == null &&
                  item.post.approved > 0 &&
                  item.post.state != RecruitmentState.cancelled &&
                  item.post.state != RecruitmentState.deleted,
            )
            .toList(),
        matches: matches,
        clubs: clubs,
        cancelled: cancelled,
      );
    });
  }

  /// 달력에 저장했지만 취소되었거나 참가하지 않게 된 앞으로의 경기. 지난 기록과 메모는 그대로 둡니다.
  Future<Set<String>> _cancelledMatches() async {
    final calendar = widget.calendar;
    try {
      await calendar.load();
    } catch (_) {
      return const {}; // 저장된 일정은 달력이 직접 다시 읽습니다.
    }
    final today = calendarDayKey(DateTime.now());
    final saved = {
      for (final entry in calendar.entries)
        if (entry.id.startsWith('match:') &&
            entry.note.isEmpty &&
            calendarDayKey(entry.day).compareTo(today) >= 0)
          entry.id,
    };
    if (saved.isEmpty) return const {};
    final memberId = calendar.practiceMemberId;
    final matches = await MatchApi.fetchMatches(memberId: memberId)
        .timeout(const Duration(seconds: 15), onTimeout: () => null);
    if (matches == null) return const {};
    return saved.difference({
      for (final match in matches)
        if (isMatchParticipant(match, memberId)) 'match:${match['id']}',
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _confirmed;
    final schedule = data == null
        ? const <String, ({CalendarEntry entry, Widget page})>{}
        : groupSchedule(
            context,
            widget.api,
            data.events ?? const [],
            data.posts ?? const [],
            clubs: data.clubs ?? const [],
          );
    final failed = data != null && (data.events == null || data.posts == null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RallyCalendarPanel(
          calendar: widget.calendar,
          linkedEntries: [for (final item in schedule.values) item.entry],
          onLinkedEntryTap: (entry) {
            if (schedule[entry.id] case final item?) _open(item.page);
          },
          // 모임이 달력에 있으면 그 모임의 경기를 따로 표시하지 않습니다.
          emptyText: failed
              ? unreadGroupEntries
              : data == null && widget.calendar.practiceMemberId.isNotEmpty
              ? loadingGroupEntries
              : noCalendarEntries,
          hiddenEntryIds: {
            ...?data?.cancelled,
            for (final link in data?.matches ?? const <MatchLink>[])
              if (schedule.containsKey('club-event:${link.eventId}') ||
                  schedule.containsKey('recruitment:${link.recruitmentId}'))
                'match:${link.matchId}',
          },
        ),
        if (_signedOut)
          const LoginPrompt('모임 일정을 보려면 다시 로그인해 주세요.')
        else if (failed)
          TextButton(
            onPressed: _load,
            child: const Text('모임 일정을 불러오지 못했어요. 다시 시도'),
          ),
      ],
    );
  }
}
