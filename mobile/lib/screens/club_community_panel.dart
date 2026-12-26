import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';
import '../widgets/login_prompt.dart';

import '../services/club_api.dart';
import '../services/club_board_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/group_venue.dart';
import '../services/proximity/club_proximity_api.dart';
import '../services/recruitment_api.dart';
import 'club_board_screen.dart';
import 'club_event_detail.dart';
import 'club_schedule_calendar.dart';
import '../widgets/rally_date_calendar.dart';
import 'club_editor.dart';
import 'club_finance_screen.dart';
import 'club_home_summary.dart';
import 'club_profile.dart';
import 'club_proximity_screen.dart';
import 'club_proximity_widgets.dart';
import 'group_widgets.dart';
import 'joint_activity_section.dart';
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
  bool _showCalendar = false;
  DateTime _calendarDate = DateUtils.dateOnly(DateTime.now());
  RallyCalendarView _calendarView = RallyCalendarView.month;
  String _memberQuery = '';
  BoardCategory? _boardCategory;
  final _joinMessage = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _joinMessage.dispose();
    super.dispose();
  }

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
    if (_section == section && !_publicProfile) return;
    setState(() {
      _section = section;
      _data = _fetch()..ignore();
      _error = null;
    });
    _scrollToTop();
  }

  void _openNotices() {
    _boardCategory = null;
    _select(_ClubSection.board);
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
        .push<void>(glassPopupRoute(context, builder: (_) => page));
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
          if (error.needsRefresh) _data = _fetch()..ignore();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(ClubEntry entry, {Club? club, ClubNotice? notice}) async {
    await Navigator.of(context).push<bool>(
      glassPopupRoute(
        context,
        builder: (_) => ClubEditor(
          entry: entry,
          club: club,
          notice: notice,
          venueSearch: GroupVenueSearch(
            client: widget.api.transport.client,
            baseUrl: widget.api.transport.baseUrl,
          ),
          save: (values) async {
            if (entry == ClubEntry.club) {
              await ClubApi(widget.api.transport)
                  .save(values, id: widget.api.clubId);
            } else if (entry == ClubEntry.notice) {
              if (notice?.id case final id?) {
                await widget.api.editNotice(id, values);
              } else {
                await widget.api.addNotice(values);
              }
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
      glassPopupRoute(
        context,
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

  Future<void> _removeMember(ClubMemberProfile member) async {
    final id = member.id;
    if (id == null || member.owner || _busy) return;
    final confirmed = await confirmGroupAction(
      context,
      '회원 자격을 종료할까요?',
      '회원 자격 종료',
      detail:
          '${member.name}님의 회원 권한과 예정된 회원 참석 신청이 종료됩니다. 기존 활동·정산 기록은 보존됩니다.',
    );
    if (mounted && confirmed) await _update(() => widget.api.removeMember(id));
  }

  Future<void> _appoint(ClubMemberProfile member) async {
    final id = member.id;
    if (id == null || member.owner || _busy) return;
    final label = member.staff ? '운영진 해제' : '운영진 지정';
    final confirmed = await confirmGroupAction(
      context,
      member.staff
          ? '${member.name}님을 운영진에서 해제할까요?'
          : '${member.name}님을 운영진으로 지정할까요?',
      label,
      detail: member.staff ? '일반 회원으로 돌아갑니다.' : '공지, 일정, 출석, 가입 신청, 게시글 정리를 함께 할 수 있습니다. 회비와 모집, 회원 자격 종료는 운영자만 합니다.',
    );
    if (mounted && confirmed) {
      await _update(() => widget.api.appoint(id, !member.staff));
    }
  }

  Future<void> _deleteNotice(ClubNotice notice) async {
    final id = notice.id;
    if (id == null || _busy) return;
    final confirmed = await confirmGroupAction(
      context,
      '공지를 삭제할까요?',
      '삭제',
      detail: '‘${notice.title}’ 공지가 모든 회원에게서 사라지며 되돌릴 수 없습니다.',
    );
    if (mounted && confirmed) await _update(() => widget.api.removeNotice(id));
  }

  Future<void> _handOver(ClubCommunity data) async {
    if (_busy) return;
    final candidates = data.roster.where(
      (member) => !member.owner && member.id != null,
    );
    final next = await showDialog<ClubMemberProfile>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('새 운영자 선택'),
        children: [
          if (candidates.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('위임할 수 있는 회원이 없습니다. 먼저 회원의 가입을 승인해 주세요.'),
            ),
          for (final member in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, member),
              child: Text(member.name),
            ),
        ],
      ),
    );
    if (!mounted || next == null) return;
    final confirmed = await confirmGroupAction(
      context,
      '${next.name}님에게 운영자를 위임할까요?',
      '위임',
      detail: '위임하면 바로 운영 권한이 넘어가고 나는 일반 회원이 됩니다. 동호회 모집 글도 새 운영자가 관리합니다. 되돌리려면 새 운영자가 다시 위임해야 합니다.',
    );
    if (mounted && confirmed) {
      await _update(() => widget.api.handOver(next.id!));
    }
  }

  Future<void> _close() async {
    if (_busy) return;
    final confirmed = await confirmGroupAction(
      context,
      '동호회 운영을 종료할까요?',
      '운영 종료',
      detail: '예정된 일정과 진행 중인 모집, 대기 중인 가입 신청이 모두 취소되고 동호회가 검색에서 사라집니다. 지난 활동·게시글·회비 기록은 회원이 계속 볼 수 있습니다. 종료한 동호회는 다시 열 수 없습니다.',
    );
    if (mounted && confirmed) await _update(widget.api.close);
  }

  Widget? _membershipAction(ClubCommunity data) {
    if (data.closed) return const Text('운영이 종료된 동호회입니다.');
    if (!data.signedIn) return const LoginPrompt('가입하려면 로그인해 주세요.');
    return switch (data.membership) {
      ClubMembership.none ||
      ClubMembership.cancelled ||
      ClubMembership.rejected => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ApplicationMessageField(controller: _joinMessage, enabled: !_busy),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _update(
                    () => widget.api.join(message: _joinMessage.text.trim()),
                  ),
            child: const Text('가입 신청'),
          ),
        ],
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
        (section) =>
            data.isOwner ||
            data.canManage ||
            section != _ClubSection.operations,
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
          if (club != null)
            ClubProfileCard(
              club: club,
              compact: !public,
              api: widget.recruitmentApi,
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${data.signedIn ? data.membership.label : '미로그인'}${data.staff ? ' · 운영진' : ''}${data.closed ? ' · 운영 종료' : ''}',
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
            if (member && !data.isOwner)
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
            if (member &&
                !kIsWeb &&
                defaultTargetPlatform == TargetPlatform.android)
              ClubProximityEntry(
                api: ClubProximityApi(widget.api.transport, widget.api.clubId),
                clubName: club?.name,
                onlyRunning: data.closed || activeSection != _ClubSection.home,
                margin: const EdgeInsets.only(bottom: 16),
                onOpen: () => _open(
                  ClubProximityScreen(
                    api: ClubProximityApi(
                      widget.api.transport,
                      widget.api.clubId,
                    ),
                    clubName: club?.name,
                  ),
                  refresh: true,
                ),
              ),
            if (activeSection == _ClubSection.home)
              ..._home(data, openPosts, club),
            if (activeSection == _ClubSection.schedule)
              ..._events(data, owner, club),
            if (activeSection == _ClubSection.board)
              ClubBoardPanel(
                api: ClubBoardApi(widget.api.transport, widget.api.clubId),
                notices: data.notices,
                initialCategory: _boardCategory,
                onCategoryChanged: (category) => _boardCategory = category,
                onAuthorizationFailure: _reload,
                onCreateNotice: owner && !_busy
                    ? () => _edit(ClubEntry.notice)
                    : null,
                onEditNotice: owner && !_busy
                    ? (notice) => _edit(ClubEntry.notice, notice: notice)
                    : null,
                onDeleteNotice: owner && !_busy ? _deleteNotice : null,
                readOnly: data.closed,
              ),
            if (activeSection == _ClubSection.members) ..._members(data),
            if (activeSection == _ClubSection.operations)
              if (data.closed) ...[
                const Text('운영이 종료되어 납부 확인과 장부 정리만 할 수 있습니다.'),
                _financeTile(),
              ] else
                ..._operations(data, detail),
          ],
        ],
      );
    },
  );

  Widget _heading(String title) =>
      Text(title, style: Theme.of(context).textTheme.titleMedium);

  List<Widget> _home(
    ClubCommunity data,
    Iterable<Recruitment> openPosts,
    Club? club,
  ) {
    final now = DateTime.now();
    final upcoming =
        data.events
            .where(
              (event) => [
                ClubEventStatus.upcoming,
                ClubEventStatus.inProgress,
              ].contains(event.statusAt(now)),
            )
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return [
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
          onTap: _openNotices,
        ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(onPressed: _openNotices, child: const Text('게시판 보기')),
      ),
      const Divider(),
      _heading('예정·진행 중인 일정'),
      if (upcoming.isEmpty) const GroupEmpty('예정된 일정이 없습니다.'),
      for (final event in upcoming.take(2))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(event.title),
          subtitle: Text(
            '${groupDate(context, event.startsAt)} · ${event.venue}\n'
            '${clubEventAttendance(event, now)} · ${clubEventCount(event)}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openEvent(event, club),
        ),
      if (widget.recruitmentApi != null) ...[
        const Divider(),
        JointActivitySection(
          transport: widget.api.transport,
          recruitmentApi: widget.recruitmentApi,
          clubId: widget.api.clubId,
          title: '함께 운동한 회원',
          sessions: 0,
        ),
        const Divider(),
        ClubHomeSummary(
          transport: widget.api.transport,
          clubId: widget.api.clubId,
          onOpenBoard: () => _select(_ClubSection.board),
          onOpenFinance: () => _finance(personal: true),
          readOnly: data.closed,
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

  List<Widget> _members(ClubCommunity data) {
    final roster = data.roster;
    final found = roster
        .where(
          (member) => member.name.toLowerCase().contains(
            _memberQuery.trim().toLowerCase(),
          ),
        )
        .toList();
    return [
      _heading('회원 ${roster.length}명'),
      TextFormField(
        initialValue: _memberQuery,
        decoration: const InputDecoration(
          labelText: '회원 이름 검색',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (query) => setState(() => _memberQuery = query),
      ),
      if (found.isEmpty) const GroupEmpty('검색 결과가 없습니다.'),
      for (final member in found)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text(member.name),
          subtitle: member.level == null ? null : Text(member.level!),
          trailing: member.owner
              ? const Text('운영자')
              : data.canOwn && member.id != null
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (member.staff) const Text('운영진'),
                    IconButton(
                      tooltip: member.staff ? '운영진 해제' : '운영진 지정',
                      onPressed: _busy ? null : () => _appoint(member),
                      icon: Icon(
                        member.staff
                            ? Icons.remove_moderator_outlined
                            : Icons.add_moderator_outlined,
                      ),
                    ),
                    IconButton(
                      tooltip: '회원 자격 종료',
                      onPressed: _busy ? null : () => _removeMember(member),
                      icon: const Icon(Icons.person_remove_outlined),
                    ),
                  ],
                )
              : member.staff
              ? const Text('운영진')
              : null,
        ),
    ];
  }

  List<Widget> _operations(ClubCommunity data, ClubDetail? detail) => [
    Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading('운영 현황'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: Text('회원 ${data.roster.length}명'),
                  onPressed: () => _select(_ClubSection.members),
                ),
                Chip(label: Text('가입 대기 ${data.requests.length}건')),
                ActionChip(
                  label: Text(
                    '예정 일정 ${data.events.where((event) => event.statusAt(DateTime.now()) == ClubEventStatus.upcoming).length}건',
                  ),
                  onPressed: () => _select(_ClubSection.schedule),
                ),
                if (detail != null && data.isOwner)
                  Chip(
                    label: Text(
                      '진행 모집 ${detail.recruitments.where((post) => post.state == RecruitmentState.open).length}건',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    if (detail != null && data.isOwner)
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
      subtitle: Text(
        data.isOwner ? '일정 등록 · 참가자 · 출석 · 비용 분담' : '일정 등록 · 참가자 · 출석',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _select(_ClubSection.schedule),
    ),
    if (data.isOwner) _financeTile(),
    const Divider(),
    _heading('가입 신청 (${data.requests.length})'),
    if (data.requests.isEmpty) const Text('대기 중인 신청이 없습니다.'),
    for (final request in data.requests)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(request.name),
        subtitle: request.level == null && request.message == null
            ? null
            : Text([?request.level, ?request.message].join('\n')),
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
    if (detail != null && data.isOwner) ...[
      const Divider(),
      _heading('모집 관리'),
      ClubRecruitmentList(
        posts: detail.recruitments,
        onOpen: _openRecruitment,
        onCreate: _busy ? null : () => _createRecruitment(detail.club),
      ),
    ],
    if (data.isOwner) ...[
      const Divider(),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.manage_accounts_outlined),
        title: const Text('운영자 위임'),
        subtitle: const Text('다른 회원에게 운영 권한 넘기기'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _busy ? null : () => _handOver(data),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.block_outlined),
        title: const Text('동호회 운영 종료'),
        subtitle: const Text('기록은 남기고 일정·모집 취소'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _busy ? null : _close,
      ),
    ],
  ];

  Widget _financeTile() => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.receipt_long_outlined),
    title: const Text('회비·정산 및 장부'),
    subtitle: const Text('청구 · 납부 확인 · 수입 · 지출'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => _finance(),
  );

  void _openEvent(ClubEvent event, Club? club) => _open(
    ClubEventDetailScreen(
      api: widget.api,
      eventId: event.id,
      recruitmentApi: widget.recruitmentApi,
      club: club,
    ),
    refresh: true,
  );

  List<Widget> _events(ClubCommunity data, bool owner, Club? club) {
    final now = DateTime.now();
    final events = data.events.where((event) {
      final status = event.statusAt(now);
      if (_showCalendar) {
        final date = event.startsAt;
        final day = DateUtils.dateOnly(date);
        return !day.isBefore(_calendarView.start(_calendarDate)) &&
            day.isBefore(_calendarView.end(_calendarDate));
      }
      final past =
          status == ClubEventStatus.cancelled ||
          status == ClubEventStatus.ended ||
          status == ClubEventStatus.unknownEnd;
      return _showPast == past;
    }).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final visible = !_showCalendar && _showPast ? events.reversed : events;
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
            label: const Text('목록'),
            selected: !_showCalendar,
            onSelected: (_) => setState(() => _showCalendar = false),
          ),
          ChoiceChip(
            label: const Text('달력'),
            selected: _showCalendar,
            onSelected: (_) => setState(() => _showCalendar = true),
          ),
        ],
      ),
      if (_showCalendar) ...[
        ClubScheduleCalendar.period(
          date: _calendarDate,
          view: _calendarView,
          events: data.events,
          onViewSelected: (view) => setState(() => _calendarView = view),
          onNavigate: (date) => setState(() => _calendarDate = date),
          onDaySelected: (date) => setState(() {
            _calendarDate = date;
            _calendarView = RallyCalendarView.day;
          }),
        ),
      ] else
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('예정·진행 중'),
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
        GroupEmpty(
          _showCalendar
              ? '선택한 기간의 일정이 없습니다.'
              : _showPast
              ? '지난 일정이 없습니다.'
              : '예정된 일정이 없습니다.',
        ),
      for (final event in visible) _eventCard(event, club),
    ];
  }

  Widget _eventCard(ClubEvent event, Club? club) {
    final now = DateTime.now();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => _openEvent(event, club),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${event.type.label} · ${event.statusAt(now).label}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          event.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  Text(clubEventTime(context, event)),
                  Text(event.venue),
                  Text('${clubEventCount(event)} · ${groupFee(event.fee)}'),
                  Text(clubEventAttendance(event, now)),
                ],
              ),
            ),
            if (event.canChangeAttendance(now))
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _update(
                          () => widget.api.attend(event.id, !event.attending),
                        ),
                  child: Text(event.attending ? '참석 취소' : '참석'),
                ),
              ),
            if (event.canChangeWaiting(now))
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _update(
                          () => widget.api.waitFor(event.id, !event.waiting),
                        ),
                  child: Text(event.waiting ? '대기 취소' : '대기 신청'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
