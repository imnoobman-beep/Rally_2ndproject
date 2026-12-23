import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/recruitment_api.dart';
import 'group_widgets.dart';
import 'group_venue_field.dart';

class ClubProfileCard extends StatelessWidget {
  const ClubProfileCard({super.key, required this.club, this.compact = false});
  final Club club;
  final bool compact;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(club.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text('${club.region} · ${club.venue}'),
          if (club.venueInfo case final venue? when !compact)
            GroupVenueLink(venue: venue),
          Text('${club.schedule} · 회원 ${club.memberCount}명'),
          if (!compact) ...[
            if (club.monthlyFee case final fee?) Text('월 회비 ${groupFee(fee)}'),
            if (club.joinTerms.isNotEmpty) Text('가입 조건 · ${club.joinTerms}'),
            if (club.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(club.description),
            ],
            if (club.recruiting) const Text('신규 회원 모집 중'),
          ],
        ],
      ),
    ),
  );
}

class ClubRecruitmentList extends StatelessWidget {
  const ClubRecruitmentList({
    super.key,
    required this.posts,
    required this.onOpen,
    this.onCreate,
  });
  final Iterable<Recruitment> posts;
  final ValueChanged<int> onOpen;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (onCreate != null)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: const Text('모집 글 작성'),
          ),
        ),
      if (posts.isEmpty) const GroupEmpty('표시할 동호회 모집이 없습니다.'),
      for (final post in posts)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(post.title),
          subtitle: Text('${post.type.label} · ${post.state.label}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onOpen(post.id),
        ),
    ],
  );
}
