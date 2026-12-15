import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_personal_api.dart';
import '../services/recruitment_api.dart';
import 'club_community_panel.dart';
import 'club_editor.dart';
import 'group_favorite_button.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class ClubDetailScreen extends StatefulWidget {
  const ClubDetailScreen({
    super.key,
    required this.id,
    required this.recruitmentApi,
    this.showSchedule = false,
    this.showPastSchedule = false,
  });
  final int id;
  final RecruitmentApi recruitmentApi;
  final bool showSchedule;
  final bool showPastSchedule;

  @override
  State<ClubDetailScreen> createState() => _ClubDetailScreenState();
}

class _ClubDetailScreenState extends State<ClubDetailScreen> {
  late final _api = ClubApi(widget.recruitmentApi.transport);
  late Future<ClubDetail> _club = _api.detail(widget.id);

  void _reload() => setState(() {
    _club = _api.detail(widget.id);
  });

  Future<void> _edit(Club club) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ClubEditor(
          entry: ClubEntry.club,
          club: club,
          save: (values) async {
            await _api.save(values, id: club.id);
          },
        ),
      ),
    );
    if (mounted && saved == true) _reload();
  }

  Future<void> _create(Club club) async {
    final post = await Navigator.of(context).push<Recruitment>(
      MaterialPageRoute(
        builder: (_) => RecruitmentForm(api: widget.recruitmentApi, club: club),
      ),
    );
    if (mounted && post != null) _reload();
  }

  Future<void> _open(int postId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            RecruitmentActivityScreen(api: widget.recruitmentApi, id: postId),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('동호회 상세'),
      actions: [
        GroupFavoriteButton(
          transport: widget.recruitmentApi.transport,
          target: FavoriteTarget.club,
          id: widget.id,
        ),
      ],
    ),
    body: SafeArea(
      child: GroupLoad(
        future: _club,
        retry: _reload,
        builder: (detail) {
          final club = detail.club;
          final posts = detail.manager
              ? detail.recruitments
              : detail.recruitments.where(
                  (post) => post.state == RecruitmentState.open,
                );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        club.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${club.region} · ${club.venue} · ${club.memberCount}명',
                      ),
                      Text(club.schedule),
                      if (club.monthlyFee case final fee?)
                        Text('월 회비 ${groupFee(fee)}'),
                      if (club.joinTerms.isNotEmpty)
                        Text('가입 조건 · ${club.joinTerms}'),
                      if (club.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(club.description),
                      ],
                      if (detail.manager)
                        TextButton.icon(
                          onPressed: () => _edit(club),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('동호회 정보 수정'),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ClubCommunityPanel(
                api: ClubCommunityApi(
                  widget.recruitmentApi.transport,
                  widget.id,
                ),
                club: club,
                recruitmentApi: widget.recruitmentApi,
                showSchedule: widget.showSchedule,
                showPastSchedule: widget.showPastSchedule,
              ),
              const SizedBox(height: 18),
              Text('동호회 모집', style: Theme.of(context).textTheme.titleLarge),
              if (detail.manager)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => _create(club),
                    icon: const Icon(Icons.add),
                    label: const Text('회원·번개 모집 작성'),
                  ),
                ),
              if (posts.isEmpty) const GroupEmpty('표시할 동호회 모집이 없습니다.'),
              for (final post in posts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(post.title),
                  subtitle: Text('${post.type.label} · ${post.state.label}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(post.id),
                ),
            ],
          );
        },
      ),
    ),
  );
}
