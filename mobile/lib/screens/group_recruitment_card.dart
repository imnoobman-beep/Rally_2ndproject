import '../theme/app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../services/recruitment_api.dart';
import 'group_widgets.dart';

class GroupRecruitmentCard extends StatelessWidget {
  const GroupRecruitmentCard({
    super.key,
    required this.post,
    required this.onOpen,
    this.distanceKm,
    this.note,
  });

  final Recruitment post;
  final VoidCallback onOpen;
  final double? distanceKm;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final open = post.state == RecruitmentState.open;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      post.type.label,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                  Text(
                    post.state.label,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.itemSize,
                      fontWeight: AppText.itemWeight,
                      color: open ? colors.primary : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                post.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                ),
              ),
              const SizedBox(height: 6),
              Text(groupDate(context, post.startsAt)),
              Text(
                '${post.location}${distanceKm == null ? '' : ' · ${distanceKm!.toStringAsFixed(1)}km'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if (post.clubName?.isNotEmpty == true)
                    post.clubName!
                  else if (post.author?.isNotEmpty == true)
                    post.author!,
                  '${post.approved}/${post.capacity}명',
                  groupFee(post.fee),
                  if (post.format.isNotEmpty)
                    recruitmentFormats[post.format] ?? post.format,
                ].join(' · '),
              ),
              if (note?.isNotEmpty == true)
                Text(note!, style: theme.textTheme.bodySmall),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '마감 ${groupDate(context, post.deadline)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
