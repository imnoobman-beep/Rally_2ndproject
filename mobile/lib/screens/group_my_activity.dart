import 'dart:async' show AsyncError;

import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import '../services/rally_calendar.dart';
import '../widgets/home_calendar.dart';
import 'club_detail.dart';
import 'group_schedule.dart';
import 'group_widgets.dart';
import 'joint_activity_section.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class GroupMyActivity extends StatefulWidget {
  const GroupMyActivity({
    super.key,
    this.api = const RecruitmentApi(),
    this.calendar,
  });
  final RallyCalendar? calendar;
  final RecruitmentApi api;

  @override
  State<GroupMyActivity> createState() => _GroupMyActivityState();
}

typedef _MyActivity = ({
  List<Club> joined,
  List<Club> applications,
  List<MyClubEvent> events,
  List<RecruitmentActivity> posts,
});

class _GroupMyActivityState extends State<GroupMyActivity> {
  late final _clubs = ClubApi(widget.api.transport);
  late Future<_MyActivity> _data = _fetch();

  Future<_MyActivity> _fetch() async {
    try {
      final (joined, applications, events, posts) = await (
        _clubs.mine(),
        _clubs.mine(applications: true),
        _clubs.myEvents(),
        widget.api.mine(),
      ).wait;
      return (
        joined: joined,
        applications: applications,
        events: events,
        posts: posts,
      );
    } on ParallelWaitError catch (error) {
      if (error.errors case (
        final AsyncError? clubs,
        final AsyncError? applications,
        final AsyncError? events,
        final AsyncError? posts,
      )) {
        for (final failure in [clubs, applications, events, posts]) {
          if (failure?.error case final GroupRequestException request) {
            throw request;
          }
        }
      }
      rethrow;
    }
  }

  void _reload() => setState(() {
    _data = _fetch();
  });

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      title: const Text('내 모임 활동'),
      actions: [
        IconButton(
          onPressed: _reload,
          tooltip: '새로고침',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: GroupLoad(
          future: _data,
          retry: _reload,
          unavailableHeader: widget.calendar == null
              ? null
              : FutureBuilder(
                  future: _data,
                  builder: (_, snapshot) => _calendar(
                    widget.calendar!,
                    emptyText: widget.api.guest
                        ? '로그인하면 참가하는 모임 일정을 볼 수 있어요.'
                        : snapshot.hasError
                        ? unreadGroupEntries
                        : loadingGroupEntries,
                  ),
                ),
          builder: (data) {
            final ownPosts = data.posts.where((item) => item.owner);
            final applications = data.posts.where((item) => !item.owner);
            final now = DateTime.now();
            // 서버는 최근 순으로 보내므로 곧 다가올 일정을 앞에 둡니다.
            final upcoming =
                data.events
                    .where(
                      (item) => [
                        ClubEventStatus.upcoming,
                        ClubEventStatus.inProgress,
                      ].contains(item.event.statusAt(now)),
                    )
                    .toList()
                  ..sort(
                    (a, b) => a.event.startsAt.compareTo(b.event.startsAt),
                  );
            final past = data.events.where(
              (item) => ![
                ClubEventStatus.upcoming,
                ClubEventStatus.inProgress,
              ].contains(item.event.statusAt(now)),
            );
            final entries = groupSchedule(
              context,
              widget.api,
              data.events.where((item) => !item.event.cancelled),
              data.posts.where(
                (item) =>
                    item.post.state != RecruitmentState.cancelled &&
                    item.post.state != RecruitmentState.deleted &&
                    item.myStatus != ApplicationStatus.rejected &&
                    item.myStatus != ApplicationStatus.cancelled,
              ),
              clubs: data.joined,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.calendar case final calendar?) ...[
                  _calendar(
                    calendar,
                    entries: entries.values.map((item) => item.entry).toList(),
                    onOpen: (entry) {
                      if (entries[entry.id] case final item?) _open(item.page);
                    },
                  ),
                  const SizedBox(height: 18),
                ],
                ..._section(
                  '참가 예정·진행 중 일정',
                  upcoming.map((item) => _eventTile(item, data.joined)),
                ),
                JointActivitySection(
                  key: ValueKey(data),
                  transport: widget.api.transport,
                  recruitmentApi: widget.api,
                  people: 0,
                  sessions: 2,
                  stats: true,
                ),
                const SizedBox(height: 14),
                ..._section('내가 작성한 모집', ownPosts.map(_postTile)),
                ..._section(
                  '지난 일정',
                  past.map((item) => _eventTile(item, data.joined)),
                ),
                ..._section('동호회 가입 상태', data.applications.map(_clubTile)),
                ..._section('내 모집 신청', applications.map(_postTile)),
                ..._section('소속 동호회', data.joined.map(_clubTile)),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _calendar(
    RallyCalendar calendar, {
    List<CalendarEntry> entries = const [],
    ValueChanged<CalendarEntry>? onOpen,
    String emptyText = noCalendarEntries,
  }) => HomeCalendar(
    emptyText: emptyText,
    calendar: calendar,
    attendance: const {},
    onAttend: null,
    showAttendance: false,
    kinds: const {CalendarKind.group},
    // 비회원은 모임을 등록할 수 없습니다.
    newKind: widget.api.guest ? null : CalendarKind.group,
    linkedEntries: entries,
    onLinkedEntryTap: onOpen,
    onAddEntry: calendar.practiceMemberId.isEmpty
        ? null
        : (day) => _open(RecruitmentForm(api: widget.api, initialDay: day)),
  );

  List<Widget> _section(String title, Iterable<Widget> children) => [
    Text(title, style: Theme.of(context).textTheme.titleMedium),
    if (children.isEmpty)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('내역이 없습니다.'),
      ),
    ...children,
    const SizedBox(height: 14),
  ];

  Widget _clubTile(Club club) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(club.name),
    subtitle: Text('${club.membership.label}${club.closed ? ' · 운영 종료' : ''}'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () =>
        _open(ClubDetailScreen(id: club.id, recruitmentApi: widget.api)),
  );

  Widget _eventTile(MyClubEvent item, List<Club> clubs) {
    final event = item.event;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(event.title),
      subtitle: Text(groupEventDetails(context, item)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openEvent(item, clubs),
    );
  }

  Future<void> _openEvent(MyClubEvent item, List<Club> clubs) => _open(
    groupEventPage(
      widget.api,
      item,
      club: clubs.where((club) => club.id == item.clubId).firstOrNull,
    ),
  );

  Widget _postTile(RecruitmentActivity item) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(item.post.title),
    subtitle: Text(groupPostDetails(context, item)),
    trailing: const Icon(Icons.chevron_right),
    onTap: () =>
        _open(RecruitmentActivityScreen(api: widget.api, id: item.post.id)),
  );
}
