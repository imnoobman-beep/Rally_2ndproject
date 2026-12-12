import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import 'recruitment_activity.dart';

class GroupMyActivity extends StatefulWidget {
  const GroupMyActivity({super.key, required this.api});

  final RecruitmentApi api;

  @override
  State<GroupMyActivity> createState() => _GroupMyActivityState();
}

class _GroupMyActivityState extends State<GroupMyActivity> {
  late Future<List<RecruitmentActivity>> _posts = widget.api.mine();

  void _reload() {
    final posts = widget.api.mine();
    setState(() {
      _posts = posts;
    });
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecruitmentActivityScreen(api: widget.api, id: id),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('내 활동')),
    body: SafeArea(
      child: FutureBuilder<List<RecruitmentActivity>>(
        future: _posts,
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
          final items = snapshot.requireData;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final owner in [true, false]) ...[
                Text(
                  owner ? '내가 작성한 모집' : '내가 신청한 모집',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (!items.any((activity) => activity.owner == owner))
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('아직 내역이 없습니다.'),
                  ),
                for (final activity in items.where(
                  (activity) => activity.owner == owner,
                ))
                  ListTile(
                    title: Text(activity.post.title),
                    subtitle: Text(
                      activity.myStatus?.label ??
                          (activity.open ? '모집 중' : '모집 마감'),
                    ),
                    onTap: () => _open(activity.post.id),
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
