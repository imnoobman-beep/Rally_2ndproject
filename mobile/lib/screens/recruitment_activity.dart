import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';
import '../widgets/login_prompt.dart';

import '../services/activity_link_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/group_personal_api.dart';
import '../services/recruitment_api.dart';
import '../services/recruitment_talk_api.dart';
import 'activity_links_section.dart';
import 'club_checkin_screen.dart';
import 'group_favorite_button.dart';
import 'group_widgets.dart';
import 'group_venue_field.dart';
import 'recruitment_form.dart';
import 'recruitment_talk_screen.dart';

class RecruitmentActivityScreen extends StatefulWidget {
  const RecruitmentActivityScreen({
    super.key,
    required this.api,
    required this.id,
  });
  final RecruitmentApi api;
  final int id;

  @override
  State<RecruitmentActivityScreen> createState() =>
      _RecruitmentActivityScreenState();
}

class _RecruitmentActivityScreenState extends State<RecruitmentActivityScreen> {
  late Future<RecruitmentActivity> _activity = widget.api.activity(widget.id);
  final _message = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _talk(Recruitment post) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecruitmentTalkScreen(
          api: RecruitmentTalkApi(widget.api.transport, post.id),
          title: post.title,
        ),
      ),
    );
    if (mounted) _reload();
  }

  void _reload() => setState(() {
    _activity = widget.api.activity(widget.id);
    _error = null;
  });

  Future<void> _change(Future<RecruitmentActivity> Function() action) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await action();
      if (mounted) {
        setState(() {
          _activity = Future.value(updated);
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) {
        if (error.needsRefresh) _reload();
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(RecruitmentActivity activity) async {
    await Navigator.of(context).push<Recruitment>(
      glassPopupRoute(
        context,
        builder: (_) => RecruitmentForm(
          api: widget.api,
          post: activity.post,
          textOnly: activity.applicants.isNotEmpty,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _state(String status, String label, String detail) async {
    final confirmed = await confirmGroupAction(
      context,
      '$label할까요?',
      label,
      detail: detail,
    );
    if (!mounted || !confirmed) return;
    await _change(() async {
      if (status == 'DELETED') {
        await widget.api.delete(widget.id);
      } else {
        await widget.api.changeState(widget.id, status);
      }
      // Fetch the server's current permissions and applicant states with the post.
      return widget.api.activity(widget.id);
    });
    if (mounted && status == 'DELETED' && _error == null) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      title: const Text('모집 글 상세'),
      actions: [
        GroupFavoriteButton(
          transport: widget.api.transport,
          target: FavoriteTarget.recruitment,
          id: widget.id,
        ),
        IconButton(
          onPressed: _saving ? null : _reload,
          tooltip: '새로고침',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: GroupLoad(future: _activity, retry: _reload, builder: _details),
    ),
  );

  Widget _details(RecruitmentActivity activity) {
    final post = activity.post;
    final member = post.type == RecruitmentType.member;
    final active = post.lifecycle == 'ACTIVE';
    final open = post.state == RecruitmentState.open;
    final closed = post.state == RecruitmentState.closed;
    final full = post.state == RecruitmentState.full;
    final cancelled =
        post.state == RecruitmentState.cancelled ||
        post.state == RecruitmentState.deleted;
    final hasStarted = !post.startsAt.isAfter(DateTime.now());
    return ListView(
      shrinkWrap: isInGlassPopup(context),
      padding: const EdgeInsets.all(20),
      children: [
        Text('${post.type.label} · ${post.state.label}'),
        Text(post.title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (!member) Text('활동 ${groupDate(context, post.startsAt)}'),
        Text('신청 마감 ${groupDate(context, post.deadline)}'),
        Text(post.location),
        if (post.venueInfo case final venue?)
          GroupVenueLink(venue: venue, api: widget.api),
        if ((post.clubName ?? post.author) case final author?)
          Text('작성 · $author'),
        Text(
          '${post.approved}/${post.capacity}명 확정${member ? '' : ' · ${groupFee(post.fee)}'}',
        ),
        if (post.format.isNotEmpty)
          Text('경기 방식 · ${recruitmentFormats[post.format] ?? post.format}'),
        if (post.courtStatus.isNotEmpty)
          Text(
            '코트 · ${recruitmentCourts[post.courtStatus] ?? post.courtStatus}',
          ),
        if (post.minimum case final minimum?) Text('최소 $minimum명'),
        if (post.description.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(post.description),
        ],
        if (activity.myStatus case final status?) ...[
          const SizedBox(height: 14),
          Text(
            member && status == ApplicationStatus.approved
                ? '가입 승인'
                : status == ApplicationStatus.pending && full && !member
                ? '대기 중 · 자리가 나면 작성자가 확정합니다.'
                : status.label,
          ),
        ],
        if (hasStarted &&
            !cancelled &&
            activity.myStatus == ApplicationStatus.approved &&
            post.clubId != null &&
            post.eventId != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                glassPopupRoute(
                  context,
                  builder: (_) => ClubCheckInScreen(
                    api: ClubCommunityApi(widget.api.transport, post.clubId!),
                    eventId: post.eventId!,
                    title: post.title,
                    manager: false,
                  ),
                ),
              ),
              child: const Text('내 출석'),
            ),
          ),
        if (_error case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (activity.canTalk)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _saving ? null : () => _talk(post),
              icon: const Icon(Icons.forum_outlined),
              label: const Text('확정자 대화'),
            ),
          ),
        // 확정된 사람이 있는 모집만 경기와 영상 분석으로 이어집니다.
        if (activity.canTalk && !member)
          ActivityLinksSection(
            key: ValueKey(activity),
            transport: widget.api.transport,
            target: ActivityTarget.recruitment,
            id: post.id,
            plan: ActivityPlan(
              title: post.title,
              startsAt: post.startsAt,
              place: post.location,
              venue: post.venueInfo,
            ),
          ),
        if (activity.canApply) ...[
          if (full) const Text('정원이 찼습니다. 대기를 신청하면 자리가 났을 때 작성자가 확정합니다.'),
          ApplicationMessageField(controller: _message, enabled: !_saving),
          FilledButton(
            onPressed: _saving
                ? null
                : () => _change(
                    () => widget.api.apply(
                      post.id,
                      message: _message.text.trim(),
                    ),
                  ),
            child: Text(
              member
                  ? '가입 신청'
                  : full
                  ? '대기 신청'
                  : '참가 신청',
            ),
          ),
        ],
        if (widget.api.guest && open) const LoginPrompt('신청하려면 로그인해 주세요.'),
        if (activity.canCancel)
          OutlinedButton(
            onPressed: _saving
                ? null
                : () => _change(() => widget.api.cancel(post.id)),
            child: const Text('신청 취소'),
          ),
        if (activity.owner && post.state != RecruitmentState.deleted) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              if (active && !cancelled && post.deadline.isAfter(DateTime.now()))
                OutlinedButton(
                  onPressed: _saving ? null : () => _edit(activity),
                  child: const Text('수정'),
                ),
              if (active && (open || full))
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => _state(
                          'CLOSED',
                          '모집 마감',
                          '새 신청이 닫힙니다. 기한과 정원 내에서 기존 신청은 처리할 수 있습니다.',
                        ),
                  child: const Text('모집 마감'),
                ),
              if (!cancelled && !hasStarted)
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => _state(
                          'CANCELLED',
                          '모집 취소',
                          member
                              ? '진행 중인 가입 신청이 취소됩니다.'
                              : '진행 중인 신청과 확정된 참가가 취소됩니다.',
                        ),
                  child: const Text('모집 취소'),
                ),
              if (post.eventId == null || cancelled || hasStarted)
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => _state('DELETED', '모집 삭제', '모집 목록에서 글이 숨겨집니다.'),
                  child: const Text('삭제'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('신청자 관리', style: Theme.of(context).textTheme.titleMedium),
          if (activity.applicants.isEmpty) const Text('신청자가 없습니다.'),
          for (final applicant in activity.applicants)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(applicant.name),
              subtitle: Text(
                [
                  member && applicant.status == ApplicationStatus.approved
                      ? '가입 승인'
                      : applicant.status.label,
                  ?applicant.level,
                  ?applicant.message,
                ].join('\n'),
              ),
              trailing:
                  applicant.status != ApplicationStatus.pending || cancelled
                  ? null
                  : Wrap(
                      children: [
                        TextButton(
                          onPressed:
                              _saving ||
                                  !(open || closed) ||
                                  activity.remaining <= 0
                              ? null
                              : () => _change(
                                  () => widget.api.decide(
                                    post.id,
                                    applicant.id,
                                    ApplicationStatus.approved,
                                  ),
                                ),
                          child: const Text('승인'),
                        ),
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => _change(
                                  () => widget.api.decide(
                                    post.id,
                                    applicant.id,
                                    ApplicationStatus.rejected,
                                  ),
                                ),
                          child: const Text('거절'),
                        ),
                      ],
                    ),
            ),
        ],
      ],
    );
  }
}
