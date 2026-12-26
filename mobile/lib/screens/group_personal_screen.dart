import '../theme/app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/group_personal_api.dart';
import '../services/recruitment_api.dart';
import 'club_detail.dart';
import 'club_directory_card.dart';
import 'club_finance_screen.dart';
import 'group_recruitment_card.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';

class GroupFavoritesScreen extends StatefulWidget {
  const GroupFavoritesScreen({super.key, required this.api});
  final RecruitmentApi api;

  @override
  State<GroupFavoritesScreen> createState() => _GroupFavoritesScreenState();
}

class _GroupFavoritesScreenState extends State<GroupFavoritesScreen> {
  late final _personal = GroupPersonalApi(widget.api.transport);
  late Future<GroupFavorites> _saved = _personal.favorites();

  void _reload() {
    final saved = _personal.favorites()..ignore();
    setState(() {
      _saved = saved;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('관심 목록')),
    body: SafeArea(
      child: GroupLoad(
        future: _saved,
        retry: _reload,
        builder: (saved) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('동호회', style: Theme.of(context).textTheme.titleLarge),
            if (saved.clubs.isEmpty)
              const GroupEmpty('저장한 동호회가 없습니다.', icon: Icons.bookmark_border),
            for (final club in saved.clubs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DiscoveryClubCard(
                  club: club,
                  onOpen: () => _open(
                    ClubDetailScreen(
                      id: club.id,
                      recruitmentApi: widget.api,
                      showPublicProfile: true,
                    ),
                  ),
                ),
              ),
            const Divider(height: 28),
            Text('모집 글', style: Theme.of(context).textTheme.titleLarge),
            if (saved.recruitments.isEmpty)
              const GroupEmpty('저장한 모집 글이 없습니다.', icon: Icons.bookmark_border),
            for (final post in saved.recruitments)
              GroupRecruitmentCard(
                post: post,
                onOpen: () => _open(
                  RecruitmentActivityScreen(api: widget.api, id: post.id),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class GroupInboxScreen extends StatefulWidget {
  const GroupInboxScreen({super.key, required this.api});
  final RecruitmentApi api;

  @override
  State<GroupInboxScreen> createState() => _GroupInboxScreenState();
}

class _GroupInboxScreenState extends State<GroupInboxScreen> {
  late final _personal = GroupPersonalApi(widget.api.transport);
  late Future<({List<GroupAlert> items, bool hasMore})> _inbox = _fetch();
  bool _busy = false;

  Future<({List<GroupAlert> items, bool hasMore})> _fetch([
    List<GroupAlert> current = const [],
  ]) async {
    final page = await _personal.alerts(
      before: current.isEmpty ? null : current.last.id,
    );
    return (items: [...current, ...page], hasMore: page.length == 30);
  }

  void _load([List<GroupAlert> current = const []]) {
    final request = _fetch(current)..ignore();
    setState(() {
      _inbox = request;
    });
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on GroupRequestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _read(GroupAlert alert) => _change(() async {
    if (!alert.read) await _personal.read(alert.id);
    if (!mounted) return;
    final Widget? page = switch ((
      alert.kind,
      alert.clubId,
      alert.recruitmentId,
    )) {
      ('FINANCE', final int club, _) => ClubFinanceScreen(
        transport: widget.api.transport,
        clubId: club,
      ),
      ('COMPETITION', _, _) => null,
      (_, _, final int post) => RecruitmentActivityScreen(
        api: widget.api,
        id: post,
      ),
      (final kind, final int club, _) => ClubDetailScreen(
        id: club,
        recruitmentApi: widget.api,
        showSchedule: kind == 'EVENT' || kind == 'EVENT_CANCELLED',
        showPastSchedule: kind == 'EVENT_CANCELLED',
      ),
      _ => null,
    };
    if (page != null) {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => page));
    }
    if (mounted) _load();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('모임 알림'),
      actions: [
        TextButton(
          onPressed: _busy
              ? null
              : () => _change(() async {
                  await _personal.read();
                  if (mounted) _load();
                }),
          child: const Text('모두 읽음'),
        ),
        IconButton(
          onPressed: _busy ? null : _load,
          tooltip: '새로고침',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: GroupLoad(
        future: _inbox,
        retry: _load,
        builder: (page) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (!page.items.any((alert) => alert.kind != 'COMPETITION'))
              const GroupEmpty(
                '새로운 모임 알림이 없습니다.',
                icon: Icons.notifications_none,
              ),
            for (final alert in page.items.where(
              (alert) => alert.kind != 'COMPETITION',
            ))
              ListTile(
                leading: Icon(
                  alert.read
                      ? Icons.notifications_none
                      : Icons.notifications_active_outlined,
                ),
                title: Text(
                  alert.title,
                  style: alert.read
                      ? null
                      : const TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.itemSize,
                          fontWeight: AppText.itemWeight,
                        ),
                ),
                subtitle: Text(groupDate(context, alert.createdAt)),
                onTap: _busy ? null : () => _read(alert),
              ),
            if (page.hasMore)
              TextButton(
                onPressed: _busy ? null : () => _load(page.items),
                child: const Text('이전 알림 더 보기'),
              ),
          ],
        ),
      ),
    ),
  );
}
