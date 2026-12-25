import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';

import '../services/rally_calendar.dart' show calendarDayKey;

const _forest = Color(0xff123e2c);
const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

enum RallyCalendarView {
  month('월간', '달'),
  week('주간', '주'),
  day('일간', '날');

  const RallyCalendarView(this.label, this.unit);
  final String label;
  final String unit;

  DateTime start(DateTime date) => switch (this) {
    month => DateTime(date.year, date.month),
    week => DateUtils.addDaysToDate(date, -(date.weekday % 7)),
    day => DateUtils.dateOnly(date),
  };

  DateTime end(DateTime date) => switch (this) {
    month => DateTime(date.year, date.month + 1),
    week => DateUtils.addDaysToDate(start(date), 7),
    day => DateUtils.addDaysToDate(date, 1),
  };

  DateTime move(DateTime date, int amount) {
    final nextMonth = DateTime(date.year, date.month + amount);
    return switch (this) {
      month => DateTime(
        nextMonth.year,
        nextMonth.month,
        math.min(
          date.day,
          DateUtils.getDaysInMonth(nextMonth.year, nextMonth.month),
        ),
      ),
      week => DateUtils.addDaysToDate(date, amount * 7),
      day => DateUtils.addDaysToDate(date, amount),
    };
  }
}

/// Shared period selector and date grid. The parent owns the displayed records.
class RallyDateCalendar extends StatelessWidget {
  const RallyDateCalendar({
    super.key,
    required this.selectedDay,
    required this.view,
    this.onViewSelected,
    required this.onDaySelected,
    this.onNavigate,
    this.counts = const {},
    this.markers = const {},
    this.attendance = const {},
    this.showAttendanceSummary = false,
    this.showCountsOnGrid = false,
    this.footer,
  });

  final DateTime selectedDay;
  final RallyCalendarView view;
  final ValueChanged<RallyCalendarView>? onViewSelected;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<DateTime>? onNavigate;
  final Map<String, int> counts;
  final Map<String, Set<Color>> markers;
  final Set<String> attendance;
  final bool showAttendanceSummary;
  final bool showCountsOnGrid;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final first = view.start(selectedDay);
    final end = view.end(selectedDay);
    final last = DateUtils.addDaysToDate(end, -1);
    final today = DateUtils.dateOnly(DateTime.now());
    final title = switch (view) {
      RallyCalendarView.month => '${first.year}년 ${first.month}월',
      RallyCalendarView.week when first.year != last.year =>
        '${first.year}. ${first.month}.${first.day} ~ ${last.year}. ${last.month}.${last.day}',
      RallyCalendarView.week =>
        '${first.month}월 ${first.day}일 ~ ${last.month}월 ${last.day}일',
      RallyCalendarView.day => '${first.year}년 ${first.month}월 ${first.day}일',
    };
    final next = view.move(selectedDay, 1);
    final previous = view.move(selectedDay, -1);
    final startKey = calendarDayKey(first);
    final endKey = calendarDayKey(end);
    final total = attendance
        .where(
          (day) => day.compareTo(startKey) >= 0 && day.compareTo(endKey) < 0,
        )
        .length;
    final attendanceLabel = switch (view) {
      RallyCalendarView.month => '이달 출석 $total일',
      RallyCalendarView.week => '선택 주 출석 $total일',
      RallyCalendarView.day => total > 0 ? '출석 완료' : '출석 기록 없음',
    };
    return Card(
      margin: EdgeInsets.zero,
      elevation: 5,
      shadowColor: const Color(0x55304f3c),
      color: RallyDesign.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: RallyDesign.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff286347), Color(0xff0d3021)],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 7, 5, 11),
              child: Column(
                children: [
                  if (onViewSelected != null)
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      children: [
                        for (final option in RallyCalendarView.values)
                          ChoiceChip(
                            label: Text(option.label),
                            selected: option == view,
                            showCheckmark: false,
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 5,
                            ),
                            selectedColor: const Color(0xffd5f347),
                            backgroundColor: RallyDesign.surface,
                            labelStyle: TextStyle(
                              color: option == view
                                  ? RallyDesign.ink
                                  : RallyDesign.text,
                            ),
                            onSelected: (selected) {
                              if (selected) onViewSelected?.call(option);
                            },
                          ),
                      ],
                    ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: '이전 ${view.unit}',
                        onPressed: previous.year < 1900
                            ? null
                            : () => (onNavigate ?? onDaySelected)(previous),
                        color: Colors.white,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: view == RallyCalendarView.month
                                    ? 22
                                    : 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (showAttendanceSummary)
                              Text(
                                attendanceLabel,
                                style: const TextStyle(
                                  color: Color(0xffdfedce),
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '다음 ${view.unit}',
                        onPressed: next.year > 2200
                            ? null
                            : () => (onNavigate ?? onDaySelected)(next),
                        color: Colors.white,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (view == RallyCalendarView.day)
                  SizedBox(
                    height: 75,
                    child: _tile(selectedDay, today, daily: true),
                  )
                else ...[
                  Row(
                    children: [
                      for (final (i, label) in _weekdays.indexed)
                        Expanded(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _weekdayColor(i),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  _grid(first, today),
                ],
                if (footer != null) ...[const SizedBox(height: 9), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(DateTime first, DateTime today) {
    final offset = view == RallyCalendarView.month ? first.weekday % 7 : 0;
    final count = view == RallyCalendarView.month
        ? DateUtils.getDaysInMonth(first.year, first.month)
        : 7;
    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        crossAxisSpacing: 4,
        mainAxisSpacing: 5,
        mainAxisExtent: 47,
      ),
      itemCount: offset + count,
      itemBuilder: (context, index) {
        if (index < offset) return const SizedBox.shrink();
        final date = DateUtils.addDaysToDate(first, index - offset);
        return _tile(date, today);
      },
    );
  }

  Color _weekdayColor(int weekday) => switch (weekday) {
    0 => const Color(0xfff3a298),
    6 => const Color(0xff99d1ed),
    _ => RallyDesign.text,
  };

  Widget _tile(DateTime date, DateTime today, {bool daily = false}) {
    final key = calendarDayKey(date);
    final selected = DateUtils.isSameDay(date, selectedDay);
    final isToday = DateUtils.isSameDay(date, today);
    final attended = attendance.contains(key);
    final count = counts[key] ?? 0;
    final colors =
        markers[key] ?? (count == 0 ? const <Color>{} : {RallyDesign.green});
    final inRange = date.year >= 1900 && date.year <= 2200;
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(color: isToday ? RallyDesign.lime : RallyDesign.stroke),
    );
    void select() => onDaySelected(date);
    return Semantics(
      selected: selected,
      button: inRange,
      label:
          '${date.month}월 ${date.day}일${isToday ? ', 오늘' : ''}'
          '${attended ? ', 출석' : ''}${count > 0 ? ', 일정 $count건' : ''}',
      onTap: inRange ? select : null,
      excludeSemantics: true,
      child: Material(
        color: selected ? RallyDesign.lime : RallyDesign.raised,
        elevation: selected ? 3 : 1,
        shadowColor: const Color(0x55304f3c),
        shape: border,
        child: InkWell(
          key: ValueKey('calendar-day-${date.year}-${date.month}-${date.day}'),
          customBorder: border,
          onTap: inRange ? select : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    daily
                        ? '${date.day}일 ${_weekdays[date.weekday % 7]}요일 · $count건'
                        : '${date.day}',
                    style: TextStyle(
                      color: selected
                          ? _forest
                          : _weekdayColor(date.weekday % 7),
                      fontSize: daily ? 18 : null,
                      fontWeight: selected || isToday
                          ? FontWeight.w900
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (attended || count > 0)
                SizedBox(
                  height: 16,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: selected ? _forest : RallyDesign.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: RallyDesign.stroke),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (attended)
                              const Icon(
                                Icons.check,
                                size: 11,
                                color: RallyDesign.green,
                              ),
                            for (final color in colors)
                              Padding(
                                padding: const EdgeInsets.only(right: 2),
                                child: Icon(
                                  Icons.circle,
                                  size: 6,
                                  color: color,
                                ),
                              ),
                            if (!daily && count > 0)
                              Text(
                                showCountsOnGrid ? '$count건' : '$count',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: RallyDesign.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
