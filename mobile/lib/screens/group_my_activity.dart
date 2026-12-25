import 'dart:async' show AsyncError;

import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import 'club_detail.dart';
import 'club_event_detail.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';

class GroupMyActivity extends StatefulWidget {
  const GroupMyActivity({super.key, this.api = const RecruitmentApi()});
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
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
      child: GroupLoad(
        future: _data,
        retry: _reload,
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
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ..._section('소속 동호회', data.joined.map(_clubTile)),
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
              ..._section('내가 작성한 모집', ownPosts.map(_postTile)),
            ],
          );
        },
      ),
    ),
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
      subtitle: Text(
        '${item.clubName} · ${groupDate(context, event.startsAt)}'
        ' · ${event.statusAt(DateTime.now()).label}${event.guest ? ' · 게스트' : ''}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(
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
      ),
    );
  }

  Widget _postTile(RecruitmentActivity item) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(item.post.title),
    subtitle: Text(
      '${item.post.type.label} · ${item.post.type == RecruitmentType.member && item.myStatus == ApplicationStatus.approved ? '가입 승인' : item.myStatus?.label ?? item.post.state.label}',
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: () =>
        _open(RecruitmentActivityScreen(api: widget.api, id: item.post.id)),
  );
}
