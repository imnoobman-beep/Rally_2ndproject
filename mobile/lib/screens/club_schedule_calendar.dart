import 'package:material_ui/material_ui.dart';

import '../services/club_community_api.dart';
import '../services/rally_calendar.dart' show calendarDayKey;
import '../widgets/rally_date_calendar.dart';

class ClubScheduleCalendar extends StatelessWidget {
  const ClubScheduleCalendar({
    super.key,
    required DateTime month,
    required this.events,
    required ValueChanged<DateTime> onMonth,
    required ValueChanged<DateTime> onDay,
    DateTime? selected,
  }) : date = selected ?? month,
       view = RallyCalendarView.month,
       onNavigate = onMonth,
       onDaySelected = onDay,
       onViewSelected = null;

  const ClubScheduleCalendar.period({
    super.key,
    required this.date,
    required this.view,
    required this.events,
    required this.onViewSelected,
    required this.onNavigate,
    required this.onDaySelected,
  });

  final DateTime date;
  final RallyCalendarView view;
  final List<ClubEvent> events;
  final ValueChanged<RallyCalendarView>? onViewSelected;
  final ValueChanged<DateTime> onNavigate;
  final ValueChanged<DateTime> onDaySelected;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final event in events) {
      final day = calendarDayKey(event.startsAt);
      counts.update(day, (value) => value + 1, ifAbsent: () => 1);
    }
    return RallyDateCalendar(
      selectedDay: date,
      view: view,
      counts: counts,
      showCountsOnGrid: true,
      onViewSelected: onViewSelected,
      onNavigate: onNavigate,
      onDaySelected: onDaySelected,
    );
  }
}
