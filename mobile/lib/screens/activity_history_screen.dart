import 'package:material_ui/material_ui.dart';

import '../services/activity_link_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/match_api.dart';
import '../services/match_score.dart';
import '../services/recruitment_api.dart';
import '../widgets/glass_popup.dart';
import 'activity_links_section.dart';
import 'club_detail.dart';
import 'club_event_detail.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';

typedef _History = ({ActivityHistory groups, List<dynamic> matches});

/// 모임, 출석, 매칭, 공동 활동, 경기, 영상 분석 기록을 원본에서 읽어 한곳에 보여 줍니다.
class ActivityHistoryScreen extends StatefulWidget {
  const ActivityHistoryScreen({
    super.key,
    required this.memberId,
    this.api = const RecruitmentApi(),
  });
  final String memberId;
  final RecruitmentApi api;

  @override
  State<ActivityHistoryScreen> createState() => _ActivityHistoryScreenState();
}

class _ActivityHistoryScreenState extends State<ActivityHistoryScreen> {
  late Future<_History> _data = _fetch();

  Future<_History> _fetch() async {
    final reading = MatchApi.fetchMatches(memberId: widget.memberId);
    final groups = await ActivityLinkApi(widget.api.transport).history();
    final matches = await reading;
    if (matches == null) {
      throw const GroupRequestException('경기 기록을 불러오지 못했습니다.');
    }
    return (
      groups: groups,
      matches: matches
          .where(
            (match) =>
                isMatchParticipant(match, widget.memberId) &&
                isMatchOver(match) &&
                // 상대가 모이지 않은 채 지나간 경기는 하지 않은 경기입니다.
                (isMatchScored(match) ||
                    ((match['participantCount'] as num?)?.toInt() ?? 1) > 1),
          )
          .toList(),
    );
  }

  void _reload() {
    final next = _fetch()..ignore();
    setState(() {
      _data = next;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      title: const Text('활동 이력'),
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
        child: GroupLoad(future: _data, retry: _reload, builder: _content),
      ),
    ),
  );

  Widget _content(_History data) {
    final groups = data.groups;
    final now = DateTime.now();
    final held = groups.recruitments
        .where((post) => !post.startsAt.isAfter(now))
        .length;
    final present = groups.events
        .where((event) => event.checkIn == ClubCheckInStatus.present)
        .length;
    var wins = 0, losses = 0, unknown = 0, unscored = 0;
    for (final match in data.matches) {
      if (MatchScore.fromMatch(match).isEmpty) {
        unscored++;
        continue;
      }
      switch (_outcome(match)) {
        case '승':
          wins++;
        case '패':
          losses++;
        default:
          unknown++;
      }
    }
    final linked = {for (final link in groups.matches) link.matchId};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '참가, 출석, 경기, 공동 활동은 서로 다른 기록입니다. 개인 연습은 마이페이지의 연습 기록에서 확인하세요.',
        ),
        ..._section('소속 동호회', [
          for (final club in groups.clubs)
            _tile(
              club.name,
              '${club.owner
                  ? '운영자'
                  : club.staff
                  ? '운영진'
                  : '회원'}${club.closed ? ' · 운영 종료' : ''} · 참가 ${club.events}회 · 출석 확인 ${club.present}회',
              () => _open(
                ClubDetailScreen(id: club.id, recruitmentApi: widget.api),
              ),
            ),
        ]),
        ..._section('모임 참가 확정 ${groups.events.length}회 · 출석 $present회', [
          for (final event in groups.events)
            _tile(
              event.title,
              '${event.clubName} · ${groupDate(context, event.startsAt)}\n'
              '${event.guest ? '게스트 참가' : '참가 확정'} · 출석 ${event.checkIn.label}',
              // 게스트에게는 동호회 일정 상세가 열리지 않습니다.
              event.guest
                  ? null
                  : () => _open(
                      ClubEventDetailScreen(
                        api: ClubCommunityApi(
                          widget.api.transport,
                          event.clubId,
                        ),
                        eventId: event.id,
                        recruitmentApi: widget.api,
                        clubName: event.clubName,
                      ),
                    ),
            ),
        ]),
        ..._section('모집·파트너 매칭 ($held회)', [
          for (final post in groups.recruitments)
            _tile(
              post.title,
              '${post.startsAt.isAfter(now) ? '예정 · ' : ''}${post.type.label} · ${groupDate(context, post.startsAt)} · ${post.owner ? '내가 모집' : '참가 확정'}'
              '${post.partners.isEmpty ? '' : '\n함께한 사람 ${post.partners.join(', ')}'}',
              () => _open(
                RecruitmentActivityScreen(api: widget.api, id: post.id),
              ),
            ),
        ]),
        ..._section('블루투스 공동 활동 (${groups.companions.length}명)', [
          for (final person in groups.companions)
            _tile(
              person.name,
              '함께 활동한 날 ${person.days}일 · 최근 ${groupDay(person.lastAt)}',
              null,
            ),
        ]),
        ..._section(
          '경기 (${data.matches.length}회)',
          [
            for (final match in data.matches)
              _tile(
                '${match['title'] ?? ''}',
                '${match['matchDate'] ?? ''} · ${match['matchType'] ?? ''}'
                    '${linked.contains(match['id']) ? ' · 모임 경기' : ''}\n${_summary(match)}',
                () => _open(
                  MatchAnalysisScreen(
                    transport: widget.api.transport,
                    matchId: (match['id'] as num).toInt(),
                  ),
                ),
              ),
          ],
          note: data.matches.isEmpty
              ? null
              : '승 $wins · 패 $losses${unknown == 0 ? '' : ' · 승패 미확인 $unknown'}'
                    '${unscored == 0 ? '' : ' · 점수 미등록 $unscored'}',
        ),
        ..._section('연결된 영상 분석 (${groups.analyses.length}개)', [
          for (final item in groups.analyses)
            _tile(
              item.title,
              '${item.activity} · ${item.statusLabel}\n'
              '분석 대상 ${item.subject}${item.mine ? '' : ' · 올린 사람 ${item.uploader}'}',
              item.canOpen
                  ? () => Navigator.of(
                      context,
                    ).push<void>(linkedResultRoute(widget.api.transport, item))
                  : null,
            ),
        ]),
      ],
    );
  }

  /// 복식은 팀을 저장하지 않으므로 등록자가 아니면 승패를 알 수 없습니다.
  String _outcome(dynamic match) {
    final score = MatchScore.fromMatch(match);
    final won = score.winner * -matchViewerSide(match, widget.memberId);
    return score.isEmpty || won == 0
        ? ''
        : won > 0
        ? '승'
        : '패';
  }

  String _summary(dynamic match) {
    final score = MatchScore.fromMatch(match);
    if (score.isEmpty) return '점수 미등록';
    final outcome = _outcome(match);
    return outcome.isEmpty ? score.summary : '${score.summary} · $outcome';
  }

  List<Widget> _section(String title, List<Widget> children, {String? note}) =>
      [
        const SizedBox(height: 18),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (note != null) Text(note),
        if (children.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('기록이 없습니다.'),
          ),
        ...children,
      ];

  Widget _tile(String title, String subtitle, VoidCallback? onTap) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: onTap == null ? null : const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}
