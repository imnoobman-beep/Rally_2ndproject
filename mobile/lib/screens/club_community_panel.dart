import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_board_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/proximity/club_proximity_api.dart';
import '../services/proximity/club_proximity_controller.dart';
import '../services/recruitment_api.dart';
import 'club_board_screen.dart';
import 'club_checkin_screen.dart';
import 'club_editor.dart';
import 'club_finance_screen.dart';
import 'club_home_summary.dart';
import 'club_profile.dart';
import 'club_proximity_screen.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class ClubCommunityPanel extends StatefulWidget {
  const ClubCommunityPanel({
    super.key,
    required this.api,
    this.recruitmentApi,
    this.showPublicProfile = false,
    this.showSchedule = false,
    this.showPastSchedule = false,
  });
  final ClubCommunityApi api;
  final RecruitmentApi? recruitmentApi;
  final bool showPublicProfile;
  final bool showSchedule;
  final bool showPastSchedule;

  @override
  State<ClubCommunityPanel> createState() => _ClubCommunityPanelState();
}

enum _ClubSection {
  home('홈'),
  schedule('일정'),
  board('게시판'),
  members('회원'),
  operations('운영 관리');

  const _ClubSection(this.label);
  final String label;
}

typedef _ClubView = ({ClubCommunity community, ClubDetail? detail});

class _ClubCommunityPanelState extends State<ClubCommunityPanel> {
  late Future<_ClubView> _data = _fetch();
  late _ClubSection _section = widget.showSchedule
      ? _ClubSection.schedule
      : _ClubSection.home;
  late bool _publicProfile = widget.showPublicProfile;
  late bool _showPast = widget.showPastSchedule;
  bool _busy = false;
  String? _error;

  Future<_ClubView> _fetch({ClubCommunity? community}) async {
    final info = community ?? await widget.api.view();
    final detail = widget.recruitmentApi == null
        ? null
        : await ClubApi(widget.api.transport).detail(widget.api.clubId);
    return (community: info, detail: detail);
  }

  void _reload() => setState(() {
    _data = _fetch()..ignore();
    _error = null;
  });

  void _scrollToTop() {
    final position = Scrollable.maybeOf(context)?.position;
    if (position != null && position.hasPixels) {
      position.jumpTo(position.minScrollExtent);
    }
  }

  void _select(_ClubSection section) {
    setState(() {
      _section = section;
      _data = _fetch()..ignore();
      _error = null;
    });
    _scrollToTop();
  }

  void _showProfile(bool value) {
    setState(() {
      _publicProfile = value;
      _data = _fetch()..ignore();
      _error = null;
    });
    _scrollToTop();
  }

  Future<void> _open(Widget page, {bool refresh = false}) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (refresh && mounted) _reload();
  }

  void _finance({int? eventId, bool personal = false}) {
    _open(
      ClubFinanceScreen(
        transport: widget.api.transport,
        clubId: widget.api.clubId,
        eventId: eventId,
        personal: personal,
      ),
      refresh: true,
    );
  }

  Future<void> _update(Future<ClubCommunity> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await action();
      if (mounted) {
        setState(() {
          _data = _fetch(community: data)..ignore();
          if (!data.canEnter) {
            _section = _ClubSection.home;
          }
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          if (error.isAuthorizationFailure) _data = _fetch()..ignore();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(ClubEntry entry, {Club? club}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ClubEditor(
          entry: entry,
          club: club,
          save: (values) async {
            if (entry == ClubEntry.club) {
              await ClubApi(widget.api.transport)
                  .save(values, id: widget.api.clubId);
            } else if (entry == ClubEntry.notice) {
              await widget.api.addNotice(values);
            } else {
              await widget.api.addEvent(values);
            }
          },
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _createRecruitment(Club club) async {
    final api = widget.recruitmentApi;
    if (api == null) return;
    await Navigator.of(context).push<Recruitment>(
      MaterialPageRoute(
        builder: (_) => RecruitmentForm(api: api, club: club),
      ),
    );
    if (mounted) _reload();
  }

  void _openRecruitment(int id) {
    final api = widget.recruitmentApi;
    if (api != null) {
      _open(RecruitmentActivityScreen(api: api, id: id), refresh: true);
    }
  }

  Future<void> _leave() async {
    final confirmed = await confirmGroupAction(
      context,
      '동호회에서 탈퇴할까요?',
      '탈퇴',
      detail: '예정된 모임의 참석 신청도 취소됩니다.',
    );
    if (mounted && confirmed) await _update(widget.api.leave);
  }

  Widget? _membershipAction(ClubCommunity data) {
    if (!data.signedIn) return const Text('가입하려면 로그인해 주세요.');
    return switch (data.membership) {
      ClubMembership.none ||
      ClubMembership.cancelled ||
      ClubMembership.rejected => FilledButton(
        onPressed: _busy ? null : () => _update(widget.api.join),
        child: const Text('가입 신청'),
      ),
      ClubMembership.pending => OutlinedButton(
        onPressed: _busy ? null : () => _update(widget.api.leave),
        child: const Text('가입 신청 취소'),
      ),
      ClubMembership.member || ClubMembership.owner => null,
    };
  }

  @override
  Widget build(BuildContext context) => GroupLoad(
    future: _data,
    retry: _reload,
    builder: (view) {
      final data = view.community;
      final detail = view.detail;
      final club = detail?.club;
      final owner = data.canManage;
      final member = data.canEnter;
      final public = !member || _publicProfile;
      final memberAction = _membershipAction(data);
      final sections = _ClubSection.values.where(
        (section) => owner || section != _ClubSection.operations,
      );
      final activeSection = sections.contains(_section)
          ? _section
          : _ClubSection.home;
      final openPosts =
          detail?.recruitments.where(
            (post) => post.state == RecruitmentState.open,
          ) ??
          const <Recruitment>[];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (club != null) ClubProfileCard(club: club, compact: !public),
          Row(
            children: [
              Expanded(
                child: Text(
                  data.signedIn ? data.membership.label : '미로그인',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: _busy ? null : _reload,
                tooltip: '동호회 활동 새로고침',
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (public) ...[
            if (memberAction != null)
              Align(alignment: Alignment.centerLeft, child: memberAction),
            if (member)
              FilledButton.icon(
                onPressed: _busy ? null : () => _showProfile(false),
                icon: const Icon(Icons.groups_outlined),
                label: const Text('동호회 공간 입장'),
              ),
            if (member && !owner)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy ? null : _leave,
                  child: const Text('동호회 탈퇴'),
                ),
              ),
            if (detail != null) ...[
              const SizedBox(height: 16),
              _heading('진행 중인 모집'),
              ClubRecruitmentList(posts: openPosts, onOpen: _openRecruitment),
            ],
          ] else ...[
            if (club != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : () => _showProfile(true),
                  child: const Text('공개 프로필 보기'),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final section in sections)
                  ChoiceChip(
                    label: Text(section.label),
                    selected: activeSection == section,
                    onSelected: _busy ? null : (_) => _select(section),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (activeSection == _ClubSection.home) ..._home(data, openPosts),
            if (activeSection == _ClubSection.schedule)
              ..._events(data, owner, club),
            if (activeSection == _ClubSection.board)
              ClubBoardPanel(
                api: ClubBoardApi(widget.api.transport, widget.api.clubId),
                notices: data.notices,
                onAuthorizationFailure: _reload,
                onCreateNotice: owner && !_busy
                    ? () => _edit(ClubEntry.notice)
                    : null,
              ),
            if (activeSection == _ClubSection.members) ..._members(data),
            if (activeSection == _ClubSection.operations && owner)
              ..._operations(data, detail),
          ],
        ],
      );
    },
  );

  Widget _heading(String title) =>
      Text(title, style: Theme.of(context).textTheme.titleMedium);

  List<Widget> _home(ClubCommunity data, Iterable<Recruitment> openPosts) {
    final now = DateTime.now();
    final proximity = ClubProximityApi(widget.api.transport, widget.api.clubId);
    final upcoming =
        data.events
            .where((event) => !event.cancelled && event.startsAt.isAfter(now))
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return [
      if (data.canEnter &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) ...[
        ListenableBuilder(
          listenable: ClubProximityController.activityChanges,
          builder: (context, _) {
            final phase = ClubProximityController.phaseFor(proximity);
            final active = phase == ClubActivityPhase.active;
            final colors = Theme.of(context).colorScheme;
            return Card(
              margin: const EdgeInsets.symmetric(vertical: 8),
              color: colors.primaryContainer,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: CircleAvatar(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  child: Icon(
                    active ? Icons.bluetooth_searching : Icons.bluetooth,
                  ),
                ),
                title: const Text('함께 운동하기'),
                subtitle: Text(switch (phase) {
                  ClubActivityPhase.active => '활동 기록 중 · 현재 상태 보기',
                  ClubActivityPhase.starting ||
                  ClubActivityPhase.initializing => '활동 준비 중',
                  ClubActivityPhase.stopping => '활동 종료 처리 중',
                  ClubActivityPhase.cleanupRequired => '블루투스 종료 확인 필요',
                  ClubActivityPhase.idle => '동호회원 근접 인식 및 활동 기록',
                }),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(ClubProximityScreen(api: proximity)),
              ),
            );
          },
        ),
        const Divider(),
      ],
      _heading('주요 공지'),
      if (data.notices.isEmpty)
        const GroupEmpty('아직 공지가 없습니다.', icon: Icons.campaign_outlined),
      for (final notice in data.notices.take(2))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(notice.title),
          subtitle: Text(
            notice.body,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => _select(_ClubSection.board),
        ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: () => _select(_ClubSection.board),
          child: const Text('게시판 보기'),
        ),
      ),
      const Divider(),
      _heading('다가오는 일정'),
      if (upcoming.isEmpty) const GroupEmpty('예정된 일정이 없습니다.'),
      for (final event in upcoming.take(2))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(event.title),
          subtitle: Text(
            '${groupDate(context, event.startsAt)} · ${event.venue}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            _showPast = false;
            _select(_ClubSection.schedule);
          },
        ),
      if (widget.recruitmentApi != null) ...[
        const Divider(),
        ClubHomeSummary(
          transport: widget.api.transport,
          clubId: widget.api.clubId,
          onOpenBoard: () => _select(_ClubSection.board),
          onOpenFinance: () => _finance(personal: true),
        ),
        const Divider(),
        _heading('진행 중인 모집'),
        ClubRecruitmentList(posts: openPosts.take(2), onOpen: _openRecruitment),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => _showProfile(true),
            child: const Text('전체 모집 보기'),
          ),
        ),
      ],
    ];
  }

  List<Widget> _members(ClubCommunity data) => [
    _heading('회원 ${data.members.length}명'),
    for (final member in data.members)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.person_outline),
        title: Text(member),
      ),
  ];

  List<Widget> _operations(ClubCommunity data, ClubDetail? detail) => [
    if (detail != null)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.settings_outlined),
        title: const Text('동호회 정보 및 가입 조건'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _busy ? null : () => _edit(ClubEntry.club, club: detail.club),
      ),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.calendar_today_outlined),
      title: const Text('일정 관리'),
      subtitle: const Text('일정 등록 · 참가자 · 출석 · 비용 분담'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _select(_ClubSection.schedule),
    ),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.receipt_long_outlined),
      title: const Text('회비·정산 및 장부'),
      subtitle: const Text('청구 · 납부 확인 · 수입 · 지출'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _finance(),
    ),
    const Divider(),
    _heading('가입 신청 (${data.requests.length})'),
    if (data.requests.isEmpty) const Text('대기 중인 신청이 없습니다.'),
    for (final request in data.requests)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(request.name),
        trailing: Wrap(
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _update(() => widget.api.decide(request.id, true)),
              child: const Text('승인'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _update(() => widget.api.decide(request.id, false)),
              child: const Text('거절'),
            ),
          ],
        ),
      ),
    if (detail != null) ...[
      const Divider(),
      _heading('모집 관리'),
      ClubRecruitmentList(
        posts: detail.recruitments,
        onOpen: _openRecruitment,
        onCreate: _busy ? null : () => _createRecruitment(detail.club),
      ),
    ],
  ];

  List<Widget> _events(ClubCommunity data, bool owner, Club? club) {
    final now = DateTime.now();
    final events = data.events
        .where(
          (event) =>
              _showPast == (event.cancelled || !event.startsAt.isAfter(now)),
        )
        .toList();
    return [
      if (owner)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _busy ? null : () => _edit(ClubEntry.event, club: club),
            icon: const Icon(Icons.add),
            label: const Text('일정 등록'),
          ),
        ),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('예정'),
            selected: !_showPast,
            onSelected: (_) => setState(() => _showPast = false),
          ),
          ChoiceChip(
            label: const Text('지난 일정·취소'),
            selected: _showPast,
            onSelected: (_) => setState(() => _showPast = true),
          ),
        ],
      ),
      if (events.isEmpty)
        GroupEmpty(_showPast ? '지난 일정이 없습니다.' : '예정된 일정이 없습니다.'),
      for (final event in _showPast ? events.reversed : events)
        _eventCard(event, owner, club),
    ];
  }

  Widget _eventCard(ClubEvent event, bool owner, Club? club) {
    final now = DateTime.now();
    final future = !event.cancelled && event.startsAt.isAfter(now);
    final open = future && event.deadline.isAfter(now);
    final max = event.capacity;
    final canAttend =
        !event.guest &&
        (event.attending
            ? future
            : open && (max == null || event.attendees < max));
    final count = max == null
        ? '${event.attendees}명 참석'
        : '${event.attendees}/$max명 참석';
    final summary = [
      '${event.type.label} · ${event.cancelled
          ? '취소'
          : future
          ? '예정'
          : '종료'}',
      '${groupDate(context, event.startsAt)} · ${event.venue}',
      '$count · ${groupFee(event.fee)}',
      '신청 마감 ${groupDate(context, event.deadline)}',
    ].join('\n');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(event.title, style: Theme.of(context).textTheme.titleMedium),
            Text(summary),
            if (event.participants.isNotEmpty)
              Text('참가자 ${event.participants.join(', ')}'),
            if (event.guest) const Text('게스트로 참가 확정'),
            Wrap(
              spacing: 6,
              children: [
                if (canAttend)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _update(
                            () => widget.api.attend(event.id, !event.attending),
                          ),
                    child: Text(event.attending ? '참석 취소' : '참석'),
                  ),
                if (owner &&
                    widget.recruitmentApi != null &&
                    (event.guestRecruitmentId != null || open))
                  TextButton(
                    onPressed: _busy ? null : () => _guestPost(event, club),
                    child: Text(
                      event.guestRecruitmentId == null ? '게스트 모집' : '게스트 모집 관리',
                    ),
                  ),
                if (owner && future)
                  TextButton(
                    onPressed: _busy ? null : () => _cancel(event),
                    child: const Text('일정 취소'),
                  ),
                if (!event.cancelled && !future && (owner || event.attending))
                  TextButton(
                    onPressed: () => _open(
                      ClubCheckInScreen(
                        api: widget.api,
                        eventId: event.id,
                        title: event.title,
                        manager: owner,
                      ),
                      refresh: true,
                    ),
                    child: Text(owner ? '출석 관리' : '내 출석'),
                  ),
                if (owner && !event.cancelled && !future)
                  TextButton(
                    onPressed: () => _finance(eventId: event.id),
                    child: const Text('비용 분담'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _guestPost(ClubEvent event, Club? club) async {
    final api = widget.recruitmentApi!;
    final postId = event.guestRecruitmentId;
    await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => postId == null
            ? RecruitmentForm(api: api, club: club, event: event)
            : RecruitmentActivityScreen(api: api, id: postId),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _cancel(ClubEvent event) async {
    final confirm = await confirmGroupAction(
      context,
      '이 일정을 취소할까요?',
      '일정 취소',
      detail: '연결된 게스트 모집과 참가 신청도 취소됩니다.',
    );
    if (mounted && confirm) {
      await _update(() => widget.api.cancelEvent(event.id));
    }
  }
}
