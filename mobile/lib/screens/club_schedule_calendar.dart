import 'package:material_ui/material_ui.dart';

import '../services/club_community_api.dart';

/// Month calendar with a day count. The parent owns selection across reloads.
class ClubScheduleCalendar extends StatelessWidget {
  const ClubScheduleCalendar({
    super.key,
    required this.month,
    required this.events,
    required this.onMonth,
    required this.onDay,
    this.selected,
  });
  final DateTime month;
  final DateTime? selected;
  final List<ClubEvent> events;
  final ValueChanged<DateTime> onMonth, onDay;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final offset = first.weekday % 7;
    final rows = (offset + count + 6) ~/ 7;
    final colors = Theme.of(context).colorScheme;
    final today = DateTime.now();
    final counts = <int, int>{};
    for (final event in events) {
      final day = event.startsAt;
      if (day.year == month.year && day.month == month.month) {
        counts.update(day.day, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '이전 달',
                  onPressed: () =>
                      onMonth(DateTime(month.year, month.month - 1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${month.year}년 ${month.month}월',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: '다음 달',
                  onPressed: () =>
                      onMonth(DateTime(month.year, month.month + 1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final name in ['일', '월', '화', '수', '목', '금', '토'])
                  Expanded(child: Text(name, textAlign: TextAlign.center)),
              ],
            ),
            for (var row = 0; row < rows; row++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final day = row * 7 + col - offset + 1;
                          if (day < 1 || day > count) {
                            return const SizedBox(height: 52);
                          }
                          final date = DateTime(month.year, month.month, day);
                          final active = DateUtils.isSameDay(selected, date);
                          final amount = counts[day] ?? 0;
                          return Semantics(
                            button: true,
                            selected: active,
                            label: '${month.month}월 $day일, 일정 $amount건',
                            child: InkWell(
                              key: ValueKey(
                                'calendar-day-${date.year}-${date.month}-$day',
                              ),
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => onDay(date),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 52,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  color: active
                                      ? colors.primaryContainer
                                      : null,
                                  border: DateUtils.isSameDay(today, date)
                                      ? Border.all(color: colors.primary)
                                      : null,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '$day',
                                      style: TextStyle(
                                        fontWeight: active
                                            ? FontWeight.bold
                                            : null,
                                      ),
                                    ),
                                    if (amount > 0)
                                      Text(
                                        '$amount건',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(color: colors.primary),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
