import 'package:material_ui/material_ui.dart';

import '../services/activity_link_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/joint_activity_api.dart';
import '../services/recruitment_api.dart';
import '../widgets/glass_popup.dart';
import 'activity_links_section.dart';
import 'club_event_detail.dart';
import 'group_widgets.dart';

String jointDuration(Duration value) => value.inHours > 0
    ? '${value.inHours}시간 ${value.inMinutes % 60}분'
    : value.inMinutes > 0
    ? '${value.inMinutes}분'
    : '${value.inSeconds}초';

/// 함께 뛴 경기 요약. 승패는 단식만 알 수 있습니다.
String? companionMatches(Companion person) => person.matches == 0
    ? null
    : '경기 ${person.matches}회'
          '${person.wins + person.losses == 0 ? '' : ' (단식 ${person.wins}승 ${person.losses}패)'}';

/// 함께 운동한 회원 한 명. 어느 화면에서나 같은 순서로 보여 줍니다.
class CompanionTile extends StatelessWidget {
  const CompanionTile(this.person, {super.key, this.action});
  final Companion person;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const CircleAvatar(child: Icon(Icons.person_outline)),
    title: Text(
      [person.name, ?person.level].join(' · '),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text(
      [
        person.days == 0
            ? '함께 운동한 기록 없음'
            : '함께 운동한 날 ${person.days}일 · 누적 ${jointDuration(person.total)}',
        [
          if (person.lastAt case final last?) '최근 ${groupDay(last)}',
          ?companionMatches(person),
        ].join(' · '),
      ].where((line) => line.isNotEmpty).join('\n'),
    ),
    trailing: action,
  );
}

/// 공동 운동 기록과, 그때의 일정·경기·영상. 블루투스를 켜지 않고 읽기만 합니다.
class JointActivitySection extends StatefulWidget {
  const JointActivitySection({
    super.key,
    required this.transport,
    this.recruitmentApi,
    this.clubId,
    this.title = '함께 운동한 기록',
    this.people = 3,
    this.sessions = 1,
    this.stats = false,
    this.full = false,
  });

  final GroupClient transport;
  final RecruitmentApi? recruitmentApi;
  final int? clubId;
  final String title;

  /// 미리보기에서 보여 줄 개수. [full]이면 모두 보여 줍니다.
  final int people, sessions;
  final bool stats, full;

  @override
  State<JointActivitySection> createState() => _JointActivitySectionState();
}

class _JointActivitySectionState extends State<JointActivitySection> {
  late Future<JointActivity> _data = _fetch();
  bool _linking = false;

  Future<JointActivity> _fetch() =>
      JointActivityApi(widget.transport).view(clubId: widget.clubId)..ignore();

  void _reload() {
    final next = _fetch();
    setState(() {
      _data = next;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    if (mounted) _reload();
  }

  /// 이 영상을 올리기 전에 끝난 가까운 기록의 경기와 참가 일정. 추천한 날이 먼저 옵니다.
  static List<({(ActivityTarget, int) value, String title, String subtitle})>
  _places(JointSession suggested, JointVideo video, JointActivity data) {
    final sessions = [
      suggested,
      for (final session in data.sessions)
        if (session != suggested &&
            session.startedAt.isBefore(video.uploadedAt) &&
            video.uploadedAt.difference(session.endedAt) <=
                const Duration(days: 3))
          session,
    ];
    return [
      for (final session in sessions) ...[
        for (final match in session.matches)
          if (match.finished)
            (
              value: (ActivityTarget.match, match.id),
              title: match.title,
              subtitle:
                  '${groupDay(session.startedAt)} · ${match.matchType} 경기 · ${match.time}',
            ),
        for (final event in session.events)
          if (event.attending)
            (
              value: (ActivityTarget.event, event.id),
              title: event.title,
              subtitle:
                  '${groupDay(session.startedAt)} · ${event.clubName} 일정 전체',
            ),
      ],
    ];
  }

  /// 추천은 후보만 좁힙니다. 활동과 분석 대상은 모두 사용자가 고릅니다.
  Future<void> _linkVideo(
    JointSession session,
    JointVideo video,
    JointActivity data,
  ) async {
    if (_linking) return;
    final picked = await pickFromSheet<(ActivityTarget, int)>(
      context,
      title: '어느 경기의 영상인가요?',
      note:
          '‘${video.title}’ · ${groupDay(video.uploadedAt)} 업로드\n'
          '촬영 시각은 알 수 없으니 직접 골라 주세요.',
      items: _places(session, video, data),
    );
    if (picked == null || !mounted) return;
    setState(() => _linking = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final api = ActivityLinkApi(widget.transport);
      final links = await api.view(picked.$1, picked.$2);
      if (!mounted || !await linkVideo(context, api, links, video.id)) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('영상을 연결했습니다. 공유하기 전에는 나만 볼 수 있습니다.')),
      );
      if (mounted) _reload();
    } on GroupRequestException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      if (mounted && error.needsRefresh) _reload();
    } finally {
      if (mounted) setState(() => _linking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!widget.full)
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
      GroupLoad(
        future: _data,
        retry: _reload,
        builder: (data) {
          if (data.sessions.isEmpty && data.companions.isEmpty) {
            return data.incomplete
                ? _incomplete()
                : const GroupEmpty(
                    '아직 함께 운동한 기록이 없습니다.\n서로 근접 인식을 켜고 운동하면 여기에 쌓입니다.',
                    icon: Icons.bluetooth_searching,
                  );
          }
          final people = widget.full
              ? data.companions
              : data.companions.take(widget.people);
          final sessions = widget.full
              ? data.sessions
              : data.sessions.take(widget.sessions);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data.incomplete) _incomplete(),
              if (widget.stats || widget.full) _stats(data),
              if (widget.full && people.isNotEmpty) _heading('함께 운동한 회원'),
              for (final person in people) CompanionTile(person),
              if (widget.full && sessions.isNotEmpty) _heading('날짜별 기록'),
              for (final session in sessions) _session(session, data),
              if (sessions.any(
                (session) =>
                    session.videos.isNotEmpty ||
                    session.matches.any((match) => !match.linked),
              ))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    '연결되지 않은 경기와 영상은 시간이 가까워 추천한 것입니다. 블루투스 기록만으로 영상 속 인물을 확정하지 않습니다.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (widget.full && data.count > data.sessions.length)
                Text(
                  '최근 ${data.sessions.length}회까지 보여 줍니다. 위 합계에는 이전 기록도 모두 들어 있습니다.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (!widget.full)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _open(
                      JointActivityScreen(
                        transport: widget.transport,
                        recruitmentApi: widget.recruitmentApi,
                        clubId: widget.clubId,
                      ),
                    ),
                    child: const Text('함께 운동한 기록 전체 보기'),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _incomplete() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: _reload,
      child: const Text('일부 기록을 불러오지 못했습니다. 다시 시도'),
    ),
  );

  Widget _stats(JointActivity data) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              for (final (label, value) in [
                ('공동 운동일', '${data.days}일'),
                ('운동 횟수', '${data.count}회'),
                ('누적 시간', jointDuration(data.total)),
                ('함께한 회원', '${data.companions.length}명'),
                ('함께 뛴 경기', '${data.matches}회'),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.bodySmall),
                    Text(value, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
            ],
          ),
          if (widget.full) ...[
            const SizedBox(height: 10),
            Text(
              '횟수는 하루에 1회로 세고(동호회별로 켜던 이전 기록은 동호회마다 1회), 여러 회원과 겹친 시간은 한 번만 더합니다. 경기는 함께 운동한 시간에 그 회원과 뛴 내 경기입니다.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _session(JointSession session, JointActivity data) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [groupDay(session.startedAt), ?session.clubName].join(' · '),
              style: theme.textTheme.titleSmall,
            ),
            Text(
              '${groupTime(session.startedAt)} ~ ${groupTime(session.endedAt)} · 함께한 시간 ${jointDuration(session.total)}',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final person in session.people)
                  GroupTag(
                    '${person.name} ${jointDuration(person.total)}${person.first ? ' · 첫 운동' : ''}',
                  ),
              ],
            ),
            for (final event in session.events)
              _link(
                Icons.event_outlined,
                event.title,
                event.attending ? '참가한 일정' : '같은 시간의 동호회 일정',
                () => _open(
                  ClubEventDetailScreen(
                    api: ClubCommunityApi(widget.transport, event.clubId),
                    eventId: event.id,
                    recruitmentApi: widget.recruitmentApi,
                    clubName: event.clubName,
                  ),
                ),
              ),
            for (final match in session.matches)
              _link(
                Icons.sports_tennis,
                match.title,
                '${match.linked ? '연결된 경기' : '같은 시간의 내 경기'} · ${match.matchType} · ${match.time}'
                '${match.nearbyPlayers.isEmpty ? '' : '\n가까이 있던 참가자 ${match.nearbyPlayers.join(', ')}'}',
                () => _openMatch(match),
              ),
            for (final item in session.analyses)
              _link(
                Icons.analytics_outlined,
                item.title,
                '${item.statusLabel} · 분석 대상 ${item.subject}',
                item.canOpen
                    ? () => Navigator.of(context)
                          .push<void>(linkedResultRoute(widget.transport, item))
                    : null,
              ),
            for (final video in session.videos)
              _link(
                Icons.video_library_outlined,
                video.title,
                '이날 영상일 수 있어요 · ${groupDay(video.uploadedAt)} 업로드\n'
                '눌러서 경기나 일정, 분석 대상을 골라 연결하세요.',
                _linking ? null : () => _linkVideo(session, video, data),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMatch(JointMatch match) => _open(
    MatchAnalysisScreen(transport: widget.transport, matchId: match.id),
  );

  Widget _link(
    IconData icon,
    String title,
    String detail,
    VoidCallback? onTap,
  ) => ListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(detail),
    trailing: onTap == null ? null : const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class JointActivityScreen extends StatelessWidget {
  const JointActivityScreen({
    super.key,
    required this.transport,
    this.recruitmentApi,
    this.clubId,
  });
  final GroupClient transport;
  final RecruitmentApi? recruitmentApi;
  final int? clubId;

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(title: const Text('함께 운동한 기록')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: JointActivitySection(
          transport: transport,
          recruitmentApi: recruitmentApi,
          clubId: clubId,
          full: true,
        ),
      ),
    ),
  );
}

/// 일정 시간 안에서 가까이 있던 회원과 시간. 참가자를 확인할 때 참고만 하고 출석을 바꾸지 않습니다.
class EventJointRecords extends StatefulWidget {
  const EventJointRecords({
    super.key,
    required this.transport,
    required this.eventId,
  });
  final GroupClient transport;
  final int eventId;

  @override
  State<EventJointRecords> createState() => _EventJointRecordsState();
}

class _EventJointRecordsState extends State<EventJointRecords> {
  late Future<List<JointPerson>> _people = _fetch();

  Future<List<JointPerson>> _fetch() =>
      JointActivityApi(widget.transport).event(widget.eventId)..ignore();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      Text('이 시간에 함께 운동한 회원', style: Theme.of(context).textTheme.titleMedium),
      GroupLoad(
        future: _people,
        retry: () => setState(() {
          _people = _fetch();
        }),
        builder: (people) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('일정 시간에 남은 근접 기록이 없습니다.'),
              )
            else
              const Text('일정 시간 안의 블루투스 기록만 더했습니다. 출석으로 자동 처리되지 않습니다.'),
            for (final person in people)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text([person.name, ?person.level].join(' · ')),
                subtitle: Text(
                  '${groupTime(person.startedAt)} ~ ${groupTime(person.endedAt)} · ${jointDuration(person.total)}'
                  '${person.participant ? '' : '\n참가 신청 명단에 없는 회원'}',
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
