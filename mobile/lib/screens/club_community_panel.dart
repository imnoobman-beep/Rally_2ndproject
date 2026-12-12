import 'package:material_ui/material_ui.dart';

import '../services/club_community_api.dart';
import '../services/group_client.dart';
import 'club_editor.dart';

class ClubCommunityPanel extends StatefulWidget {
  const ClubCommunityPanel({super.key, required this.api});

  final ClubCommunityApi api;

  @override
  State<ClubCommunityPanel> createState() => _ClubCommunityPanelState();
}

class _ClubCommunityPanelState extends State<ClubCommunityPanel> {
  late Future<ClubCommunity> _data = widget.api.view();
  bool _busy = false;
  String? _error;

  void _reload() {
    final data = widget.api.view();
    setState(() {
      _data = data;
      _error = null;
    });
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('동호회에서 탈퇴할까요?'),
        content: const Text('예정된 모임의 참석 신청도 취소됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('계속 활동'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('탈퇴'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _update(widget.api.leave);
  }

  Widget? _membershipAction(ClubCommunity data) {
    if (!data.signedIn) return const Text('가입하려면 로그인 또는 개발용 사용자 설정이 필요합니다.');
    return switch (data.membership) {
      ClubMembership.none => FilledButton(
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
  Widget build(BuildContext context) => FutureBuilder<ClubCommunity>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        return TextButton(
          onPressed: _reload,
          child: Text(
            error is GroupRequestException ? error.message : '동호회 활동을 다시 불러오기',
          ),
        );
      }
      final data = snapshot.requireData;
      final owner = data.membership == ClubMembership.owner;
      final member = owner || data.membership == ClubMembership.member;
      final memberAction = _membershipAction(data);
      final locale = MaterialLocalizations.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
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
          ?memberAction,
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (owner) ...[
            const SizedBox(height: 12),
            Text('가입 신청', style: Theme.of(context).textTheme.titleMedium),
            if (data.requests.isEmpty) const Text('대기 중인 신청이 없습니다.'),
            for (final request in data.requests)
              ListTile(
                title: Text(request.name),
                trailing: Wrap(
                  children: [
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _update(
                              () => widget.api.decide(request.id, true),
                            ),
                      child: const Text('승인'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _update(
                              () => widget.api.decide(request.id, false),
                            ),
                      child: const Text('거절'),
                    ),
                  ],
                ),
              ),
          ],
          if (member) ...[
            const SizedBox(height: 16),
            Text('동호회 공지', style: Theme.of(context).textTheme.titleMedium),
            if (owner)
              OutlinedButton(
                onPressed: _busy ? null : () => _edit(ClubEntry.notice),
                child: const Text('공지 쓰기'),
              ),
            if (data.notices.isEmpty) const Text('아직 공지가 없습니다.'),
            for (final notice in data.notices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(notice.title),
                subtitle: Text(notice.body),
              ),
            const SizedBox(height: 16),
            Text('정기 모임 일정', style: Theme.of(context).textTheme.titleMedium),
            if (owner)
              OutlinedButton(
                onPressed: _busy ? null : () => _edit(ClubEntry.event),
                child: const Text('일정 등록'),
              ),
            if (data.events.isEmpty) const Text('등록된 일정이 없습니다.'),
            for (final event in data.events)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(event.title),
                subtitle: Text(
                  '${locale.formatCompactDate(event.startsAt)} · '
                  '${locale.formatTimeOfDay(TimeOfDay.fromDateTime(event.startsAt))}\n'
                  '${event.venue} · ${event.attendees}명 참석',
                ),
                trailing: TextButton(
                  onPressed: _busy || !event.startsAt.isAfter(DateTime.now())
                      ? null
                      : () => _update(
                          () => widget.api.attend(event.id, !event.attending),
                        ),
                  child: Text(event.attending ? '참석 취소' : '참석'),
                ),
              ),
          ],
        ],
      );
    },
  );
}
