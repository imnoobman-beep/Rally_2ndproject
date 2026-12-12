import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import 'club_detail.dart';

class ClubDirectory extends StatefulWidget {
  const ClubDirectory({super.key, required this.recruitmentApi});

  final RecruitmentApi recruitmentApi;

  @override
  State<ClubDirectory> createState() => _ClubDirectoryState();
}

class _ClubDirectoryState extends State<ClubDirectory> {
  late final _api = ClubApi(widget.recruitmentApi.transport);
  final _name = TextEditingController();
  final _region = TextEditingController();
  late Future<List<Club>> _clubs = _api.search();

  @override
  void dispose() {
    _name.dispose();
    _region.dispose();
    super.dispose();
  }

  void _search() {
    final clubs = _api.search(
      name: _name.text.trim(),
      region: _region.text.trim(),
    );
    setState(() {
      _clubs = clubs;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('동호회 찾기')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: '동호회 이름'),
            onSubmitted: (_) => _search(),
          ),
          TextField(
            controller: _region,
            decoration: const InputDecoration(labelText: '활동 지역'),
            onSubmitted: (_) => _search(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _search,
            icon: const Icon(Icons.search),
            label: const Text('검색'),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Club>>(
            future: _clubs,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                final error = snapshot.error;
                return TextButton(
                  onPressed: _search,
                  child: Text(
                    error is GroupRequestException
                        ? error.message
                        : '다시 시도해 주세요.',
                  ),
                );
              }
              final clubs = snapshot.requireData;
              if (clubs.isEmpty) return const Text('조건에 맞는 동호회가 없습니다.');
              return Column(
                children: [
                  for (final club in clubs)
                    ListTile(
                      title: Text(club.name),
                      subtitle: Text(
                        '${club.region} · ${club.venue}\n${club.schedule}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => ClubDetailScreen(
                            id: club.id,
                            recruitmentApi: widget.recruitmentApi,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
