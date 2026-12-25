import 'package:material_ui/material_ui.dart';

import '../services/rally_calendar.dart';
import '../theme.dart';

/// 이번 주 일정과 출석을 한 줄로 보여주고, 누르면 전체 달력을 엽니다.
class HomeWeek extends StatefulWidget {
  const HomeWeek({super.key, required this.calendar, this.onOpenCalendar});

  final RallyCalendar calendar;
  final VoidCallback? onOpenCalendar;

  @override
  State<HomeWeek> createState() => _HomeWeekState();
}

class _HomeWeekState extends State<HomeWeek> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await widget.calendar.loadAttendance();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // 출석을 읽지 못하면 버튼을 잠가 기존 기록을 덮어쓰지 않습니다.
    }
  }

  Future<void> _attend() async {
    try {
      await widget.calendar.attendToday();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('출석을 저장하지 못했어요.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.calendar,
    builder: (context, _) {
      final today = DateUtils.dateOnly(DateTime.now());
      final monday = DateUtils.addDaysToDate(today, 1 - today.weekday);
      final attendance = widget.calendar.attendance;
      final attended = attendance.contains(calendarDayKey(today));
      final planned = {
        for (final entry in widget.calendar.entries) calendarDayKey(entry.day),
      };
      return Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '이번 주',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: RallyColors.muted,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: widget.onOpenCalendar,
                    child: const Text('달력 열기'),
                  ),
                ],
              ),
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _day(
                        DateUtils.addDaysToDate(monday, i),
                        today,
                        attendance,
                        planned,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                onPressed:
                    attended || !_ready || widget.calendar.savingAttendance
                    ? null
                    : _attend,
                child: Text(attended ? '오늘 출석 완료' : '오늘 출석하기'),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _day(
    DateTime day,
    DateTime today,
    Set<String> attendance,
    Set<String> planned,
  ) {
    final key = calendarDayKey(day);
    final isToday = day == today;
    final attended = attendance.contains(key);
    final hasPlan = planned.contains(key);
    return Semantics(
      label: [
        '${day.month}월 ${day.day}일',
        if (isToday) '오늘',
        if (attended) '출석',
        if (hasPlan) '일정 있음',
      ].join(', '),
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            '월화수목금토일'[day.weekday - 1],
            style: const TextStyle(fontSize: 13, color: RallyColors.muted),
          ),
          const SizedBox(height: 4),
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: attended ? RallyColors.accentSoft : null,
              border: isToday
                  ? Border.all(color: RallyColors.accent, width: 2)
                  : null,
            ),
            child: attended
                ? const Icon(Icons.check, size: 19, color: RallyColors.accent)
                : Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hasPlan ? RallyColors.ink : Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }
}
