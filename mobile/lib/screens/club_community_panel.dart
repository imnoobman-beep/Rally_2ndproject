import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_board_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import 'club_board_screen.dart';
import 'club_checkin_screen.dart';
import 'club_editor.dart';
import 'club_finance_screen.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class ClubCommunityPanel extends StatefulWidget {
  const ClubCommunityPanel({
    super.key,
    required this.api,
    this.club,
    this.recruitmentApi,
    this.showSchedule = false,
    this.showPastSchedule = false,
  });
  final ClubCommunityApi api;
  final Club? club;
  final RecruitmentApi? recruitmentApi;
  final bool showSchedule;
  final bool showPastSchedule;

  @override
  State<ClubCommunityPanel> createState() => _ClubCommunityPanelState();
}

class _ClubCommunityPanelState extends State<ClubCommunityPanel> {
  late Future<ClubCommunity> _data = widget.api.view();
  late int _section = widget.showSchedule ? 1 : 0;
  late bool _showPast = widget.showPastSchedule;
  bool _busy = false;
  String? _error;

  void _reload() => setState(() {
    _data = widget.api.view()..ignore();
    _error = null;
  });

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _finance({int? eventId}) {
    _open(
      ClubFinanceScreen(
        transport: widget.api.transport,
        clubId: widget.api.clubId,
        eventId: eventId,
      ),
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
          _data = Future.value(data);
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(ClubEntry entry) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ClubEditor(
          entry: entry,
          club: widget.club,
          save: (values) async {
            if (entry == ClubEntry.notice) {
              await widget.api.addNotice(values);
            } else {
              await widget.api.addEvent(values);
            }
          },
        ),
      ),
    );
    if (mounted && saved == true) _reload();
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
    if (!data.signedIn) return const Text('가입하려면 로그인 또는 개발용 사용자 설정이 필요합니다.');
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
      ClubMembership.member => TextButton(
        onPressed: _busy ? null : _leave,
        child: const Text('동호회 탈퇴'),
      ),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) => GroupLoad(
    future: _data,
    retry: _reload,
    builder: (data) {
      final owner = data.membership == ClubMembership.owner;
      final member = owner || data.membership == ClubMembership.member;
      final memberAction = _membershipAction(data);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data.membership.label,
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
          if (memberAction != null)
            Align(alignment: Alignment.centerLeft, child: memberAction),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (member) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final (index, label) in ['홈', '일정', '회원'].indexed)
                  ChoiceChip(
                    label: Text(label),
                    selected: _section == index,
                    onSelected: (_) => setState(() => _section = index),
                  ),
                TextButton(
                  onPressed: () => _open(
                    ClubBoardScreen(
                      api: ClubBoardApi(
                        widget.api.transport,
                        widget.api.clubId,
                      ),
                      notices: data.notices,
                    ),
                  ),
                  child: const Text('게시판'),
                ),
                TextButton(onPressed: _finance, child: const Text('회비·정산')),
              ],
            ),
            const SizedBox(height: 8),
            if (_section == 0) ..._home(data, owner),
            if (_section == 1) ..._events(data, owner),
            if (_section == 2) ..._members(data, owner),
          ],
        ],
      );
    },
  );

  List<Widget> _home(ClubCommunity data, bool owner) => [
    if (owner)
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: _busy ? null : () => _edit(ClubEntry.notice),
          child: const Text('공지 쓰기'),
        ),
      ),
    if (data.notices.isEmpty)
      const GroupEmpty('아직 공지가 없습니다.', icon: Icons.campaign_outlined),
    for (final notice in data.notices)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(notice.title),
        subtitle: Text(notice.body),
      ),
  ];

  List<Widget> _members(ClubCommunity data, bool owner) => [
    if (owner) ...[
      Text('가입 신청', style: Theme.of(context).textTheme.titleMedium),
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
      const SizedBox(height: 14),
    ],
    Text(
      '회원 ${data.members.length}명',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    for (final member in data.members)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.person_outline),
        title: Text(member),
      ),
  ];

  List<Widget> _events(ClubCommunity data, bool owner) {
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
            onPressed: _busy ? null : () => _edit(ClubEntry.event),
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
        _eventCard(event, owner),
    ];
  }

  Widget _eventCard(ClubEvent event, bool owner) {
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
                    onPressed: _busy ? null : () => _guestPost(event),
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

  Future<void> _guestPost(ClubEvent event) async {
    final api = widget.recruitmentApi!;
    final postId = event.guestRecruitmentId;
    await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => postId == null
            ? RecruitmentForm(api: api, club: widget.club, event: event)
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
