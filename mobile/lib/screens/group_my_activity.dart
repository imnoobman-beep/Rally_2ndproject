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
import 'club_event_detail.dart';
import 'group_widgets.dart';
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
              : _calendar(widget.calendar!),
          builder: (data) {
            final ownPosts = data.posts.where((item) => item.owner);
            final applications = data.posts.where((item) => !item.owner);
            final now = DateTime.now();
            final upcoming = data.events.where(
              (item) => [
                ClubEventStatus.upcoming,
                ClubEventStatus.inProgress,
              ].contains(item.event.statusAt(now)),
            );
            final past = data.events.where(
              (item) => ![
                ClubEventStatus.upcoming,
                ClubEventStatus.inProgress,
              ].contains(item.event.statusAt(now)),
            );
            final linkedRecruitments = {
              for (final item in data.events) item.event.guestRecruitmentId,
            };
            final entries =
                <String, ({CalendarEntry entry, VoidCallback open})>{
                  for (final item in data.events)
                    'club-event:${item.event.id}': (
                      entry: CalendarEntry(
                        id: 'club-event:${item.event.id}',
                        kind: CalendarKind.group,
                        day: item.event.startsAt.toLocal(),
                        title: item.event.title,
                        details: _eventDetails(item),
                      ),
                      open: () => _openEvent(item, data.joined),
                    ),
                  for (final item in data.posts)
                    if (item.post.type != RecruitmentType.member &&
                        !linkedRecruitments.contains(item.post.id))
                      'recruitment:${item.post.id}': (
                        entry: CalendarEntry(
                          id: 'recruitment:${item.post.id}',
                          kind: CalendarKind.group,
                          day: item.post.startsAt.toLocal(),
                          title: item.post.title,
                          details: _postDetails(item),
                        ),
                        open: () => _open(
                          RecruitmentActivityScreen(
                            api: widget.api,
                            id: item.post.id,
                          ),
                        ),
                      ),
                };
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.calendar case final calendar?) ...[
                  _calendar(
                    calendar,
                    entries: entries.values.map((item) => item.entry).toList(),
                    onOpen: (entry) => entries[entry.id]?.open(),
                  ),
                  const SizedBox(height: 18),
                ],
                ..._section('내가 작성한 모집', ownPosts.map(_postTile)),
                ..._section(
                  '참가 예정·진행 중 일정',
                  upcoming.map((item) => _eventTile(item, data.joined)),
                ),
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
  }) => HomeCalendar(
    calendar: calendar,
    attendance: const {},
    onAttend: null,
    showAttendance: false,
    kinds: const {CalendarKind.group},
    newKind: CalendarKind.group,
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
      subtitle: Text(_eventDetails(item)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openEvent(item, clubs),
    );
  }

  String _eventDetails(MyClubEvent item) {
    final event = item.event;
    return '${item.clubName} · ${groupDate(context, event.startsAt)}'
        '${event.endsAt == null ? '' : ' ~ ${groupDate(context, event.endsAt!)}'}'
        ' · ${event.venue}\n마감 ${groupDate(context, event.deadline)}'
        ' · ${event.statusAt(DateTime.now()).label}${event.guest ? ' · 게스트' : ''}';
  }

  Future<void> _openEvent(MyClubEvent item, List<Club> clubs) {
    final event = item.event;
    return _open(
      event.guest && event.guestRecruitmentId != null
          ? RecruitmentActivityScreen(
              api: widget.api,
              id: event.guestRecruitmentId!,
            )
          : ClubEventDetailScreen(
              api: ClubCommunityApi(widget.api.transport, item.clubId),
              eventId: event.id,
              recruitmentApi: widget.api,
              clubName: item.clubName,
              club: clubs.where((club) => club.id == item.clubId).firstOrNull,
            ),
    );
  }

  String _postDetails(RecruitmentActivity item) =>
      '${groupDate(context, item.post.startsAt)} · ${item.post.location}\n'
      '마감 ${groupDate(context, item.post.deadline)} · ${item.post.type.label} · ${item.post.type == RecruitmentType.member && item.myStatus == ApplicationStatus.approved ? '가입 승인' : item.myStatus?.label ?? item.post.state.label}';

  Widget _postTile(RecruitmentActivity item) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(item.post.title),
    subtitle: Text(_postDetails(item)),
    trailing: const Icon(Icons.chevron_right),
    onTap: () =>
        _open(RecruitmentActivityScreen(api: widget.api, id: item.post.id)),
  );
}
