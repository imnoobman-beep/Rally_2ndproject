import 'package:material_ui/material_ui.dart';

import '../services/recruitment_api.dart';
import 'recruitment_form.dart';

class GroupTab extends StatefulWidget {
  const GroupTab({
    super.key,
    required this.forest,
    required this.sand,
    this.api = const RecruitmentApi(),
  });

  final Color forest;
  final Color sand;
  final RecruitmentApi api;

  @override
  State<GroupTab> createState() => _GroupTabState();
}

class _GroupTabState extends State<GroupTab> {
  late Future<List<Recruitment>> _posts;

  @override
  void initState() {
    super.initState();
    _posts = widget.api.list();
  }

  void _reload() {
    final posts = widget.api.list();
    setState(() {
      _posts = posts;
    });
  }

  Future<void> _openForm() async {
    final created = await Navigator.of(context).push<Recruitment>(
      MaterialPageRoute(builder: (_) => RecruitmentForm(api: widget.api)),
    );
    if (!mounted || created == null) return;

    _reload();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('모집 글을 등록했습니다.')));
  }

  void _showDetails(int id) {
    Future<Recruitment>? details;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: FutureBuilder<Recruitment>(
              future: details ??= widget.api.find(id),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _loadError(snapshot.error, () {
                    final retry = widget.api.find(id);
                    update(() {
                      details = retry;
                    });
                  });
                }
                final post = snapshot.requireData;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(post.type.label),
                    Text(
                      post.title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(_dateLabel(context, post.startsAt)),
                    Text(post.location),
                    Text('모집 인원 ${post.capacity}명'),
                    if (post.description.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(post.description),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _placePreview(String title, String subtitle, IconData icon) => Card(
    color: widget.sand,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 10),
    child: ListTile(
      leading: Icon(icon, color: widget.forest),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 12),
                Text(subtitle),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _loadError(Object? error, VoidCallback retry) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      children: [
        Text(
          error is RecruitmentException ? error.message : '모집 정보를 불러오지 못했습니다.',
        ),
        TextButton(onPressed: retry, child: const Text('다시 시도')),
      ],
    ),
  );

  String _dateLabel(BuildContext context, DateTime date) {
    final locale = MaterialLocalizations.of(context);
    return '${locale.formatCompactDate(date)} · '
        '${locale.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              '파트너 모집',
              style: TextStyle(
                color: widget.forest,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            onPressed: _reload,
            tooltip: '목록 새로고침',
            icon: const Icon(Icons.refresh),
          ),
          FilledButton.icon(
            onPressed: _openForm,
            icon: const Icon(Icons.add),
            label: const Text('글 쓰기'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FutureBuilder<List<Recruitment>>(
        future: _posts,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return _loadError(snapshot.error, _reload);
          final posts = snapshot.requireData;
          if (posts.isEmpty) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('아직 등록된 모집 글이 없습니다.'),
            );
          }
          return Column(
            children: [
              for (final post in posts)
                Card(
                  color: widget.sand,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text(post.title),
                    subtitle: Text(
                      '${post.type.label} · ${_dateLabel(context, post.startsAt)}\n'
                      '${post.location} · ${post.capacity}명 모집',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showDetails(post.id),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 16),
      Text(
        '주변 구장과 모임',
        style: TextStyle(
          color: widget.forest,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      _placePreview('랠리체육관', '실내 코트 4면 · 예시 구장', Icons.place_outlined),
      _placePreview('토요 배드민턴', '정기 모임 · 12명 · 예시 모임', Icons.groups_outlined),
    ],
  );
}
