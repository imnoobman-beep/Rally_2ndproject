import '../theme/app_text.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import 'group_widgets.dart';

class MyClubCard extends StatelessWidget {
  const MyClubCard({
    super.key,
    required this.club,
    required this.onOpen,
    this.onSchedule,
  });

  final Club club;
  final VoidCallback onOpen;
  final VoidCallback? onSchedule;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final next = club.nextEventAt;
    final role = switch (club.membership) {
      _ when club.closed => '운영 종료',
      ClubMembership.owner => '운영자',
      ClubMembership.member => '회원',
      _ => club.membership.label,
    };
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      elevation: 0,
      shape: _shape(colors),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Ink(
              color: colors.primary,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.groups_outlined,
                          color: colors.onPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '회원 ${club.memberCount}명',
                            style: TextStyle(color: colors.onPrimary),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppText.family,
                              fontSize: AppText.itemSize,
                              fontWeight: AppText.itemWeight,
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      club.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontFamily: AppText.family,
                            fontSize: AppText.itemSize,
                            fontWeight: AppText.itemWeight,
                            color: colors.onPrimary,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${club.region} · ${club.venue}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.onPrimary),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.event_outlined,
                        color: colors.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '다음 모임',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              next == null
                                  ? '예정된 일정 없음'
                                  : groupDate(context, next),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontFamily: AppText.family,
                                    fontSize: AppText.detailSize,
                                    fontWeight: AppText.detailWeight,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              club.schedule,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, color: colors.outlineVariant),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '동호회 입장',
                          style: TextStyle(
                            fontFamily: AppText.family,
                            fontSize: AppText.itemSize,
                            fontWeight: AppText.itemWeight,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      if (onSchedule != null)
                        TextButton.icon(
                          onPressed: onSchedule,
                          icon: const Icon(
                            Icons.calendar_month_outlined,
                            size: 18,
                          ),
                          label: const Text('일정'),
                        ),
                      Icon(
                        Icons.arrow_forward,
                        color: colors.primary,
                        size: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DiscoveryClubCard extends StatelessWidget {
  const DiscoveryClubCard({
    super.key,
    required this.club,
    required this.onOpen,
    this.distanceKm,
  });

  final Club club;
  final VoidCallback onOpen;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Same height for every result; increase uniformly for accessibility settings.
    final height =
        152.0 +
        math.max(0.0, MediaQuery.textScalerOf(context).scale(16) - 16) * 6;
    final fee = club.monthlyFee;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      elevation: 0,
      shape: _shape(colors),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.groups_outlined,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            club.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFamily: AppText.family,
                              fontSize: AppText.itemSize,
                              fontWeight: AppText.itemWeight,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            distanceKm == null
                                ? '${club.region} · ${club.venue}'
                                : '${distanceKm!.toStringAsFixed(1)}km · ${club.venue}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Icon(
                      Icons.schedule,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        club.schedule,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: colors.outlineVariant),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        '회원 ${club.memberCount}명',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        fee == null ? '회비 미등록' : '월 회비 ${groupFee(fee)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      flex: 3,
                      child: Text(
                        club.recruiting ? '모집 중' : '모집 없음',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontFamily: AppText.family,
                          fontSize: AppText.itemSize,
                          fontWeight: AppText.itemWeight,
                          color: club.recruiting
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

RoundedRectangleBorder _shape(ColorScheme colors) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(16),
  side: BorderSide(color: colors.outlineVariant),
);
