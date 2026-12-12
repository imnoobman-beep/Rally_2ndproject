import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/recruitment_api.dart';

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
  bool _saving = false;
  String? _error;

  void _reload() {
    final activity = widget.api.activity(widget.id);
    setState(() {
      _activity = activity;
      _error = null;
    });
  }

  Future<void> _change(Future<RecruitmentActivity> Function() action) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() {
        _activity = Future.value(updated);
      });
    } on GroupRequestException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('모집 글 상세'),
      actions: [
        IconButton(
          onPressed: _saving ? null : _reload,
          tooltip: '새로고침',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<RecruitmentActivity>(
        future: _activity,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: _reload,
                child: Text(
                  '${(snapshot.error as GroupRequestException).message} 다시 시도',
                ),
              ),
            );
          }
          final activity = snapshot.requireData;
          final post = activity.post;
          final locale = MaterialLocalizations.of(context);
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(post.type.label),
              Text(
                post.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(
                '${locale.formatCompactDate(post.startsAt)} · '
                '${locale.formatTimeOfDay(TimeOfDay.fromDateTime(post.startsAt))}',
              ),
              Text(post.location),
              Text(activity.open ? '${activity.remaining}자리 남음' : '모집 마감'),
              if (post.description.isNotEmpty) Text(post.description),
              if (activity.myStatus case final status?) Text(status.label),
              if (_error case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (activity.canApply)
                FilledButton(
                  onPressed: _saving
                      ? null
                      : () => _change(() => widget.api.apply(post.id)),
                  child: const Text('참가 신청'),
                ),
              if (activity.canCancel)
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => _change(() => widget.api.cancel(post.id)),
                  child: const Text('신청 취소'),
                ),
              if (activity.owner) ...[
                const SizedBox(height: 20),
                Text('신청자 관리', style: Theme.of(context).textTheme.titleMedium),
                if (activity.applicants.isEmpty) const Text('신청자가 없습니다.'),
                for (final applicant in activity.applicants)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(applicant.name),
                    subtitle: Text(applicant.status.label),
                    trailing:
                        applicant.status == ApplicationStatus.pending &&
                            post.startsAt.isAfter(DateTime.now())
                        ? Wrap(
                            children: [
                              TextButton(
                                onPressed: _saving || !activity.open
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
                          )
                        : null,
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
