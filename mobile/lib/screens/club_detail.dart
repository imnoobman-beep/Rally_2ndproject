import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import 'club_community_panel.dart';
import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class ClubDetailScreen extends StatefulWidget {
  const ClubDetailScreen({
    super.key,
    required this.id,
    required this.recruitmentApi,
  });

  final int id;
  final RecruitmentApi recruitmentApi;

  @override
  State<ClubDetailScreen> createState() => _ClubDetailScreenState();
}

class _ClubDetailScreenState extends State<ClubDetailScreen> {
  late final _api = ClubApi(widget.recruitmentApi.transport);
  late Future<ClubDetail> _club = _api.detail(widget.id);

  void _reload() {
    final club = _api.detail(widget.id);
    setState(() {
      _club = club;
    });
  }

  Future<void> _create() async {
    final post = await Navigator.of(context).push<Recruitment>(
      MaterialPageRoute(
        builder: (_) =>
            RecruitmentForm(api: widget.recruitmentApi, clubId: widget.id),
      ),
    );
    if (mounted && post != null) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('동호회 상세')),
    body: SafeArea(
      child: FutureBuilder<ClubDetail>(
        future: _club,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return Center(
              child: TextButton(
                onPressed: _reload,
                child: Text(
                  error is GroupRequestException
                      ? error.message
                      : '다시 시도해 주세요.',
                ),
              ),
            );
          }
          final detail = snapshot.requireData;
          final club = detail.club;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(club.name, style: Theme.of(context).textTheme.headlineSmall),
              Text('활동 지역  ${club.region}'),
              Text('주 이용 구장  ${club.venue}'),
              Text('정기 모임  ${club.schedule}'),
              if (club.description.isNotEmpty) Text(club.description),
              const SizedBox(height: 24),
              Text('동호회 모집 글', style: Theme.of(context).textTheme.titleMedium),
              if (detail.manager)
                OutlinedButton(
                  onPressed: _create,
                  child: const Text('동호회 모집 글 쓰기'),
                ),
              if (detail.recruitments.isEmpty) const Text('등록된 모집 글이 없습니다.'),
              for (final post in detail.recruitments)
                ListTile(
                  title: Text(post.title),
                  subtitle: Text('${post.type.label} · ${post.location}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => RecruitmentActivityScreen(
                        api: widget.recruitmentApi,
                        id: post.id,
                      ),
                    ),
                  ),
                ),
              ClubCommunityPanel(
                api: ClubCommunityApi(
                  widget.recruitmentApi.transport,
                  widget.id,
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
