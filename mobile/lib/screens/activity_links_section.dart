import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';
import '../services/activity_link_api.dart';
import '../services/analysis_api.dart';
import '../services/auth_service.dart';
import '../services/group_client.dart';
import '../services/group_venue.dart';
import '../services/match_score.dart';
import '../widgets/glass_popup.dart';
import '../widgets/match_detail_sheet.dart';
import '../widgets/match_form_sheet.dart';
import '../widgets/match_journal_sheet.dart';
import '../widgets/venue_review_sheet.dart';
import 'analysis_result_screen.dart';
import 'analysis_tab.dart';
import 'group_venue_screen.dart';
import 'group_widgets.dart';
import 'score_board_screen.dart';

const _forest = Color(0xff123e2c);
const _lime = Color(0xffd5f347);

/// 연결된 분석 결과를 기존 결과 화면으로 엽니다.
Route<void> linkedResultRoute(GroupClient transport, LinkedAnalysis item) =>
    MaterialPageRoute(
      builder: (_) => AnalysisResultScreen(
        videoId: '${item.id}',
        title: item.title,
        forest: RallyDesign.green,
        lime: _lime,
        sand: RallyDesign.surface,
        source: LinkedResults(transport),
      ),
    );

Future<T?> _showSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: RallyDesign.background,
      builder: (_) => child,
    );

/// 항목 하나를 고르는 시트. 닫으면 null입니다.
Future<T?> pickFromSheet<T>(
  BuildContext context, {
  required String title,
  required String note,
  required List<({T value, String title, String subtitle})> items,
}) => _showSheet<T>(
  context,
  _PickList(title: title, note: note, children: items),
);

/// 영상 속 인물은 사용자가 직접 고릅니다. 연결했으면 true, 도중에 닫으면 false입니다.
Future<bool> linkVideo(
  BuildContext context,
  ActivityLinkApi api,
  ActivityLinks links,
  String videoId,
) async {
  // 빈 값은 나를 뜻합니다.
  final subject = links.people.length < 2
      ? ''
      : await pickFromSheet<String>(
          context,
          title: '누구를 분석한 영상인가요?',
          note:
              '${links.target == ActivityTarget.match ? '경기' : '모임'} 참가자 가운데 영상에서 분석한 사람을 직접 골라 주세요. '
              '블루투스 기록으로는 영상 속 인물을 알 수 없습니다. '
              '다른 참가자를 고르면 그 참가자가 동의해야 함께 볼 수 있습니다.',
          items: [
            for (final person in links.people)
              (
                value: person.me ? '' : person.key,
                title: person.me ? '나' : person.name,
                subtitle: person.level ?? '',
              ),
          ],
        );
  if (subject == null || !context.mounted) return false;
  await api.addAnalysis(
    links.target,
    links.id,
    videoId,
    subject.isEmpty ? null : subject,
  );
  return true;
}

/// 분석 목록의 등록 시각. 서버는 밀리초로 보냅니다.
DateTime? _uploadedAt(Object? value) => switch (value) {
  final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
  final String text => DateTime.tryParse(text)?.toLocal(),
  _ => null,
};

/// 경기를 등록할 때 미리 채울 모임 정보.
class ActivityPlan {
  const ActivityPlan({
    required this.title,
    required this.startsAt,
    this.endsAt,
    required this.place,
    this.venue,
  });
  final String title, place;
  final DateTime startsAt;
  final DateTime? endsAt;
  final GroupVenue? venue;
}

/// 모임 일정·모집·경기에 연결된 경기, 영상 분석, 구장 리뷰.
class ActivityLinksSection extends StatefulWidget {
  const ActivityLinksSection({
    super.key,
    required this.transport,
    required this.target,
    required this.id,
    this.plan,
  });
  final GroupClient transport;
  final ActivityTarget target;
  final int id;

  /// 경기를 등록할 수 있는 모임이면 있습니다.
  final ActivityPlan? plan;

  @override
  State<ActivityLinksSection> createState() => _ActivityLinksSectionState();
}

class _ActivityLinksSectionState extends State<ActivityLinksSection> {
  late final _api = ActivityLinkApi(widget.transport);
  late Future<ActivityLinks> _data = _fetch();
  bool _busy = false;

  Future<ActivityLinks> _fetch() async {
    final links = await _api.view(widget.target, widget.id);
    final running = links.analyses.where((item) => item.mine && item.running);
    if (running.isEmpty) return links;
    // 분석 상태는 올린 사람이 확인할 때 서버에 저장됩니다.
    var changed = false;
    for (final item in running) {
      try {
        final status = await AnalysisApi.getStatus(item.videoId!)
            .timeout(const Duration(seconds: 5));
        changed = changed || status['status'] != item.status;
      } catch (_) {
        // 상태를 확인하지 못해도 연결된 기록은 그대로 보여 줍니다.
      }
    }
    return changed ? _api.view(widget.target, widget.id) : links;
  }

  void _reload() {
    if (!mounted) return;
    final next = _fetch()..ignore();
    setState(() {
      _data = next;
    });
  }

  void _notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _reload();
    } on GroupRequestException catch (error) {
      if (!mounted) return;
      _notice(error.message);
      if (error.needsRefresh) _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm(
    String title,
    String action,
    Future<void> Function() run, {
    String? detail,
  }) async {
    if (await confirmGroupAction(context, title, action, detail: detail) &&
        mounted) {
      await _run(run);
    }
  }

  Future<T?> _sheet<T>(Widget child) => _showSheet<T>(context, child);

  Future<void> _push(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    _reload();
  }

  void _addMatch(ActivityLinks links, ActivityPlan plan) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: false,
      backgroundColor: RallyDesign.background,
      builder: (_) => MatchFormSheet(
        forestColor: _forest,
        limeColor: _lime,
        sandColor: RallyDesign.surface,
        userId: AuthService.currentId,
        initialVenueFilter: '전체',
        onSaved: _reload,
        preset: MatchFormPreset(
          title: plan.title,
          start: plan.startsAt,
          end: plan.endsAt,
          placeName: plan.place,
          placeAddress: plan.venue?.address ?? '',
          venueType: plan.venue?.venueType ?? '',
          latitude: plan.venue?.latitude,
          longitude: plan.venue?.longitude,
          people: [
            for (final person in links.people)
              if (!person.me)
                (
                  key: person.key,
                  label: [
                    person.name,
                    ?person.level,
                    if (person.nearby) '근접 기록',
                  ].join(' · '),
                ),
          ],
          save: (match, players) async {
            try {
              await _api.addMatch(links.target, links.id, match, players);
              return null;
            } on GroupRequestException catch (error) {
              return error.message;
            }
          },
        ),
      ),
    );
  }

  Future<void> _linkMatch(ActivityLinks links) async {
    final int? picked;
    try {
      final matches = await _api.linkableMatches(links.target, links.id);
      if (!mounted) return;
      if (matches.isEmpty) {
        _notice('연결할 경기가 없습니다. 모임 날짜에 내가 등록하고 모임의 확정 참가자끼리 하는 경기만 연결할 수 있습니다.');
        return;
      }
      picked = await _sheet<int>(
        _PickList(
          title: '연결할 내 경기',
          note: '연결하면 공개 경기 목록에서 빠지고 참가자에게만 보입니다.',
          children: [
            for (final match in matches)
              (
                value: match['id'] as int,
                title: '${match['title'] ?? ''}',
                subtitle: '${match['matchDate'] ?? ''}',
              ),
          ],
        ),
      );
    } on GroupRequestException catch (error) {
      if (mounted) _notice(error.message);
      return;
    }
    if (picked == null || !mounted) return;
    final id = picked;
    await _run(() => _api.linkMatch(links.target, links.id, id));
  }

  void _openMatch(LinkedMatch linked) {
    final match = linked.match;
    final userId = AuthService.currentId;
    final over = isMatchOver(match);
    Future<void> journal(bool selfReview) async {
      if (await showMatchJournal(context, match, selfReview: selfReview)) {
        _reload();
      }
    }

    _sheet<void>(
      MatchDetailSheet(
        forestColor: _forest,
        limeColor: _lime,
        sandColor: RallyDesign.surface,
        match: match,
        isCompleted: over,
        isHost: linked.host,
        // 모임 일정이 달력에 표시되므로 경기를 따로 추가하지 않습니다.
        canAddToCalendar: false,
        userId: userId,
        isParticipant: linked.player,
        onScoreTap: () async {
          final saved = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => ScoreBoardScreen(
                match: match,
                userId: userId,
                completed: over,
              ),
            ),
          );
          if (saved == true) _reload();
        },
        onActivityTap: () => journal(false),
        onSelfReviewTap: () => journal(true),
        onReviewTap: () => _sheet<void>(
          VenueReviewWriterSheet(
            forestColor: _forest,
            match: match,
            userId: userId,
            onSubmitted: _reload,
          ),
        ),
        onAnalysisTap: () => _push(
          MatchAnalysisScreen(transport: widget.transport, matchId: linked.id),
        ),
        onChanged: _reload,
      ),
    );
  }

  Future<void> _addAnalysis(ActivityLinks links) async {
    final List<Map<String, dynamic>> videos;
    try {
      videos = await AnalysisApi.getAnalysisList().timeout(
        const Duration(seconds: 15),
      );
    } catch (_) {
      if (mounted) _notice('내 영상 분석 목록을 불러오지 못했습니다. 다시 시도해 주세요.');
      return;
    }
    if (!mounted) return;
    final picked = await _sheet<String>(
      _PickList(
        title: '연결할 영상 분석',
        note:
            '서버에서 분석한 내 영상 가운데 아직 연결하지 않은 것입니다. '
            '연결해도 공유하기 전에는 다른 참가자가 결과를 볼 수 없습니다.',
        children: [
          for (final video in videos)
            if (video['videoId'] case final String id
                when !links.linkedVideos.contains(id) &&
                    video['status'] != 'FAILED')
              (
                value: id,
                title: '${video['title'] ?? '영상 분석'}',
                subtitle: [
                  if (_uploadedAt(video['createdAt']) case final day?)
                    '${groupDay(day)} 업로드',
                  video['status'] == 'COMPLETED' ? '분석 완료' : '분석 중',
                ].join(' · '),
              ),
          (value: '', title: '새 영상 분석하기', subtitle: '분석을 요청한 뒤 다시 연결해 주세요.'),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked.isEmpty) {
      await _newAnalysis();
      if (mounted) await _addAnalysis(links);
      return;
    }
    await _run(() async {
      if (await linkVideo(context, _api, links, picked) && mounted) {
        _notice('영상을 연결했습니다. 공유하기 전에는 나만 볼 수 있습니다.');
      }
    });
  }

  Future<void> _newAnalysis() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('영상 분석')),
        body: const SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(18),
            child: AnalysisTab(
              preferServer: true,
              forest: RallyDesign.green,
              lime: _lime,
              sand: RallyDesign.surface,
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _writeReview(ActivityLinks links) async {
    final saved = await _sheet<bool>(
      EventReviewSheet(
        save: (rating, content) => _api.addReview(links.id, rating, content),
      ),
    );
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) => GroupLoad(
    future: _data,
    retry: _reload,
    builder: (links) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (links.target != ActivityTarget.match) ..._matches(links),
        ..._analyses(links),
        if (links.target == ActivityTarget.event) ..._review(links),
      ],
    ),
  );

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  List<Widget> _matches(ActivityLinks links) {
    final plan = widget.plan;
    return [
      _title('경기 (${links.matches.length})'),
      if (links.matches.isEmpty) const Text('연결된 경기가 없습니다.'),
      for (final item in links.matches)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.sports_tennis),
          title: Text('${item.match['title'] ?? ''}'),
          subtitle: Text(
            [
              '${item.match['matchType'] ?? ''} · ${_result(item.match)}'
                  '${isMatchOver(item.match) ? '' : ' · ${matchPeopleLabel(item.match)}'}',
              item.players.join(', '),
              if (item.otherDay) '모임 날짜가 바뀌었습니다. 경기 날짜를 확인해 주세요.',
            ].join('\n'),
          ),
          trailing: _matchMenu(item),
          onTap: () => _openMatch(item),
        ),
      if (links.canAddMatch && plan != null)
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _addMatch(links, plan),
              icon: const Icon(Icons.add),
              label: const Text('경기 등록'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _linkMatch(links),
              child: const Text('등록한 내 경기 연결'),
            ),
          ],
        ),
    ];
  }

  String _result(Map<String, dynamic> match) {
    final score = MatchScore.fromMatch(match);
    if (!score.isEmpty) return score.summary;
    return isMatchOver(match) ? '점수 미등록' : '예정';
  }

  Widget? _matchMenu(LinkedMatch item) {
    final (String, VoidCallback)? action = item.host
        ? item.createdHere
              ? null
              : (
                  '모임 연결 해제',
                  () => _confirm(
                    '모임과의 연결을 해제할까요?',
                    '연결 해제',
                    () => _api.unlinkMatch(item.id),
                    detail: '경기는 삭제되지 않고 다시 공개 경기 목록에 표시됩니다.',
                  ),
                )
        : item.player && !isMatchScored(item.match)
        ? (
            '이 경기에서 빠지기',
            () => _confirm(
              '이 경기의 참가자에서 빠질까요?',
              '빠지기',
              () => _api.leaveMatch(item.id),
              detail: '모임 참가는 그대로 유지됩니다.',
            ),
          )
        : null;
    if (action == null) return const Icon(Icons.chevron_right);
    return PopupMenuButton<VoidCallback>(
      enabled: !_busy,
      tooltip: '경기 관리',
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        PopupMenuItem(value: action.$2, child: Text(action.$1)),
      ],
    );
  }

  List<Widget> _analyses(ActivityLinks links) => [
    _title('영상 분석 (${links.analyses.length})'),
    if (links.analyses.isEmpty) const Text('볼 수 있는 영상 분석이 없습니다.'),
    for (final item in links.analyses) ...[
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.analytics_outlined),
        title: Text(item.title),
        subtitle: Text(
          [
            '분석 대상 ${item.subject} · ${item.statusLabel}',
            if (!item.mine) '올린 사람 ${item.uploader}',
            if (item.mine)
              !item.shared
                  ? '나만 볼 수 있음'
                  : item.aboutMe || item.subjectAgreed
                  ? '참가자에게 공유 중'
                  : '${item.subject}님의 동의를 기다리는 중'
            else if (item.aboutMe && !item.shared)
              '올린 사람이 아직 공유하지 않았습니다.',
          ].join('\n'),
        ),
        trailing: item.mine
            ? IconButton(
                tooltip: '영상 연결 해제',
                onPressed: _busy
                    ? null
                    : () => _confirm(
                        '이 활동과 영상의 연결을 해제할까요?',
                        '연결 해제',
                        () => _api.removeAnalysis(item.id),
                        detail: '영상과 분석 결과는 삭제되지 않습니다.',
                      ),
                icon: const Icon(Icons.link_off),
              )
            : item.canOpen
            ? const Icon(Icons.chevron_right)
            : null,
        onTap: item.canOpen
            ? () =>
                  Navigator.of(context)
                      .push<void>(linkedResultRoute(widget.transport, item))
            : null,
      ),
      if (item.mine)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('참가자에게 결과 공유'),
          value: item.shared,
          onChanged: _busy
              ? null
              : (value) => _run(() => _api.shareAnalysis(item.id, value)),
        )
      else if (item.aboutMe)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('내 분석을 다른 참가자에게 공유하는 데 동의'),
          value: item.subjectAgreed,
          onChanged: _busy
              ? null
              : (value) => _run(() => _api.agreeAnalysis(item.id, value)),
        ),
    ],
    if (links.participant)
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _busy ? null : () => _addAnalysis(links),
          icon: const Icon(Icons.video_library_outlined),
          label: const Text('영상 분석 연결'),
        ),
      ),
  ];

  List<Widget> _review(ActivityLinks links) {
    final mine = links.myReview;
    if (!links.participant && mine == null) return const [];
    return [
      _title('구장 리뷰'),
      if (mine != null)
        PlaceReviewTile(
          review: mine,
          onDelete: mine.id == null || _busy
              ? null
              : () => _confirm(
                  '내 구장 리뷰를 삭제할까요?',
                  '삭제',
                  () => _api.deleteReview(mine.id!),
                ),
        )
      else if (links.canReview)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _writeReview(links),
            icon: const Icon(Icons.star_outline),
            label: const Text('구장 리뷰 쓰기'),
          ),
        )
      else if (links.reviewReason case final reason?)
        Text(reason),
    ];
  }
}

/// 경기 상세에서 여는 영상 분석 연결 화면.
class MatchAnalysisScreen extends StatelessWidget {
  const MatchAnalysisScreen({
    super.key,
    required this.transport,
    required this.matchId,
  });
  final GroupClient transport;
  final int matchId;

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(title: const Text('경기 영상 분석')),
    body: SafeArea(
      child: ListView(
        shrinkWrap: isInGlassPopup(context),
        padding: const EdgeInsets.all(20),
        children: [
          const Text('이 경기를 찍은 영상 분석을 연결합니다. 공유하기 전에는 나만 볼 수 있습니다.'),
          ActivityLinksSection(
            transport: transport,
            target: ActivityTarget.match,
            id: matchId,
          ),
        ],
      ),
    ),
  );
}

class _PickList<T> extends StatelessWidget {
  const _PickList({
    required this.title,
    required this.note,
    required this.children,
  });
  final String title, note;
  final List<({T value, String title, String subtitle})> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(note),
        const SizedBox(height: 8),
        for (final item in children)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item.title),
            subtitle: item.subtitle.isEmpty ? null : Text(item.subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(context, item.value),
          ),
      ],
    ),
  );
}
