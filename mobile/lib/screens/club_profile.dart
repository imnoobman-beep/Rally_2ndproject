import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/recruitment_api.dart';
import 'group_widgets.dart';
import 'group_venue_field.dart';
import 'group_recruitment_card.dart';

class ClubProfileCard extends StatelessWidget {
  const ClubProfileCard({
    super.key,
    required this.club,
    this.compact = false,
    this.api,
  });
  final Club club;
  final bool compact;
  final RecruitmentApi? api;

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
            GroupVenueLink(venue: venue, api: api),
          Text('${club.schedule} · 회원 ${club.memberCount}명'),
          if (!compact) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  label: Text(
                    club.closed
                        ? '운영 종료'
                        : club.recruiting
                        ? '회원 모집 중'
                        : '회원 모집 없음',
                  ),
                ),
                Chip(
                  label: Text(
                    club.monthlyFee == null
                        ? '회비 미등록'
                        : '월 회비 ${groupFee(club.monthlyFee!)}',
                  ),
                ),
              ],
            ),
            const Divider(),
            Text('가입 조건', style: Theme.of(context).textTheme.titleSmall),
            Text(club.joinTerms.isEmpty ? '등록된 가입 조건이 없습니다.' : club.joinTerms),
            if (club.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('동호회 소개', style: Theme.of(context).textTheme.titleSmall),
              Text(club.description),
            ],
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
        GroupRecruitmentCard(post: post, onOpen: () => onOpen(post.id)),
    ],
  );
}
