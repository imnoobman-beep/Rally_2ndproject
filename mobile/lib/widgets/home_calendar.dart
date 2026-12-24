import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../services/mypage_store.dart';

import '../services/rally_calendar.dart';

const _forest = Color(0xff123e2c);

extension on CalendarKind {
  bool get isMyPageEntry =>
      this == CalendarKind.practice || this == CalendarKind.plan;

  Color get color => switch (this) {
    CalendarKind.hosted => _forest,
    CalendarKind.joined => const Color(0xff236987),
    CalendarKind.memo => const Color(0xff965717),
    CalendarKind.practice => const Color(0xff246582),
    CalendarKind.plan => const Color(0xff814883),
  };

  IconData get icon => switch (this) {
    CalendarKind.hosted => Icons.sports_tennis,
    CalendarKind.joined => Icons.group_outlined,
    CalendarKind.memo => Icons.sticky_note_2_outlined,
    CalendarKind.practice => Icons.edit_note,
    CalendarKind.plan => Icons.flag_outlined,
  };
}

class RallyCalendarPanel extends StatefulWidget {
  const RallyCalendarPanel({super.key, required this.calendar});

  final RallyCalendar calendar;

  @override
  State<RallyCalendarPanel> createState() => _RallyCalendarPanelState();
}

class _RallyCalendarPanelState extends State<RallyCalendarPanel> {
  late Future<void> _attendance = widget.calendar.loadAttendance();
  late Future<Box<dynamic>> _myPageStore = openMyPageStore(
    widget.calendar.practiceMemberId,
  );

  List<CalendarEntry> _myPageEntries(Box<dynamic> box) {
    final entries = <CalendarEntry>[];
    for (final kind in [CalendarKind.practice, CalendarKind.plan]) {
      final key = kind == CalendarKind.practice ? 'practice' : 'plans';
      final rows = box.get(key, defaultValue: const []) as List;
      if (rows.isEmpty) continue;
      for (final (index, row) in rows.whereType<Map>().indexed) {
        final date = DateTime.tryParse('${row['date'] ?? ''}');
        if (date == null) continue;
        final title = '${row['title'] ?? ''}'.trim();
        final drill = '${row['drill'] ?? ''}'.trim();
        entries.add(
          CalendarEntry(
            id: '$key:${row['id'] ?? index}',
            kind: kind,
            day: date,
            title: title.isNotEmpty
                ? title
                : drill.isNotEmpty
                ? drill
                : kind.label,
            details: [
              if (title.isNotEmpty && drill.isNotEmpty) drill,
              if (row['minutes'] != null) '${row['minutes']}분',
              if (kind == CalendarKind.plan && row['planType'] != null)
                '${row['planType']}',
              if (kind == CalendarKind.plan && row['done'] == true) '완료',
            ].join(' · '),
            note: '${row['memo'] ?? ''}',
          ),
        );
      }
    }
    return entries;
  }

  Future<void> _attendToday() async {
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
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _attendance,
    builder: (context, snapshot) => ListenableBuilder(
      listenable: widget.calendar,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FutureBuilder<Box<dynamic>>(
            future: _myPageStore,
            builder: (context, practiceSnapshot) {
              Widget calendar(List<CalendarEntry> practice) => HomeCalendar(
                calendar: widget.calendar,
                attendance: widget.calendar.attendance,
                practice: practice,
                onAttend:
                    snapshot.connectionState == ConnectionState.done &&
                        !snapshot.hasError &&
                        !widget.calendar.savingAttendance
                    ? _attendToday
                    : null,
              );
              final box = practiceSnapshot.data;
              if (box != null) {
                return ValueListenableBuilder(
                  valueListenable: box.listenable(keys: ['practice', 'plans']),
                  builder: (context, box, _) => calendar(_myPageEntries(box)),
                );
              }
              return Column(
                children: [
                  calendar(const []),
                  if (practiceSnapshot.hasError)
                    TextButton(
                      onPressed: () => setState(
                        () => _myPageStore = openMyPageStore(
                          widget.calendar.practiceMemberId,
                        ),
                      ),
                      child: const Text('마이페이지 기록을 읽지 못했어요. 다시 시도'),
                    ),
                ],
              );
            },
          ),
          if (snapshot.hasError)
            TextButton(
              onPressed: () => setState(
                () => _attendance = widget.calendar.loadAttendance(),
              ),
              child: const Text('출석 기록을 읽지 못했어요. 다시 시도'),
            ),
        ],
      ),
    ),
  );
}

class HomeCalendar extends StatefulWidget {
  const HomeCalendar({
    super.key,
    required this.calendar,
    required this.attendance,
    required this.onAttend,
    this.practice = const [],
  });

  final RallyCalendar calendar;
  final Set<String> attendance;
  final List<CalendarEntry> practice;
  final Future<void> Function()? onAttend;

  @override
  State<HomeCalendar> createState() => _HomeCalendarState();
}

class _HomeCalendarState extends State<HomeCalendar> {
  DateTime _selected = DateUtils.dateOnly(DateTime.now());
  late DateTime _month = DateTime(_selected.year, _selected.month);
  late Future<void> _loading = widget.calendar.load();

  void _select(DateTime date) {
    setState(() {
      _selected = date;
      _month = DateTime(date.year, date.month);
    });
  }

  void _moveMonth(int offset) {
    final next = DateTime(_month.year, _month.month + offset);
    final today = DateUtils.dateOnly(DateTime.now());
    _select(DateUtils.isSameMonth(next, today) ? today : next);
  }

  Future<void> _edit([CalendarEntry? entry]) async {
    final saved = await showDialog<DateTime>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CalendarEditor(
        calendar: widget.calendar,
        day: _selected,
        entry: entry,
      ),
    );
    if (saved != null && mounted) _select(saved);
  }

  Widget _monthCard(Map<String, List<CalendarEntry>> days, DateTime today) {
    final attendedToday = widget.attendance.contains(calendarDayKey(today));
    final offset = _month.weekday % 7;
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final total = widget.attendance
        .where((day) => day.startsWith(calendarDayKey(_month).substring(0, 7)))
        .length;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 5,
      shadowColor: const Color(0x55304f3c),
      color: const Color(0xfffffcf4),
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xffe5dfce)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(5, 12, 5, 11),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff286347), Color(0xff0d3021)],
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: '이전 달',
                  onPressed: _month.year == 1900 && _month.month == 1
                      ? null
                      : () => _moveMonth(-1),
                  color: Colors.white,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${_month.year}년 ${_month.month}월',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '이달 출석 $total일',
                        style: const TextStyle(color: Color(0xffdfedce)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '다음 달',
                  onPressed: _month.year == 2200 && _month.month == 12
                      ? null
                      : () => _moveMonth(1),
                  color: Colors.white,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    for (final (i, label) in '일월화수목금토'.split('').indexed)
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
                GridView.builder(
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
                  itemBuilder: (context, i) {
                    if (i < offset) return const SizedBox.shrink();
                    final date = DateTime(
                      _month.year,
                      _month.month,
                      i - offset + 1,
                    );
                    final key = calendarDayKey(date);
                    return _dayTile(
                      date,
                      today: date == today,
                      attended: widget.attendance.contains(key),
                      entries: days[key] ?? const [],
                    );
                  },
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    for (final kind in [
                      CalendarKind.practice,
                      CalendarKind.plan,
                    ])
                      Text.rich(
                        TextSpan(
                          style: TextStyle(
                            color: kind.color,
                            fontWeight: FontWeight.w700,
                          ),
                          children: [
                            const TextSpan(text: '● '),
                            TextSpan(text: kind.label),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: attendedToday ? null : widget.onAttend,
                    icon: const Icon(Icons.check),
                    label: Text(attendedToday ? '오늘 출석 완료' : '오늘 출석하기'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _weekdayColor(int weekday) => switch (weekday) {
    0 => const Color(0xffa13a2c),
    6 => const Color(0xff236987),
    _ => _forest,
  };

  Widget _dayTile(
    DateTime day, {
    required bool today,
    required bool attended,
    required List<CalendarEntry> entries,
  }) {
    final selected = day == _selected;
    final kinds = {for (final entry in entries) entry.kind};
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(color: today ? _forest : const Color(0xffece7d9)),
    );
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${day.month}월 ${day.day}일'
          '${today ? ', 오늘' : ''}${attended ? ', 출석' : ''}'
          '${entries.isEmpty ? '' : ', 일정 ${entries.length}개'}',
      onTap: () => _select(day),
      excludeSemantics: true,
      child: Material(
        color: selected ? const Color(0xffd5f347) : Colors.white,
        elevation: selected ? 3 : 1,
        shadowColor: const Color(0x55304f3c),
        shape: border,
        child: InkWell(
          customBorder: border,
          onTap: () => _select(day),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${day.day}',
                    style: TextStyle(
                      color: selected
                          ? _forest
                          : _weekdayColor(day.weekday % 7),
                      fontWeight: selected || today
                          ? FontWeight.w900
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 11,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      if (attended)
                        const Icon(Icons.check, size: 10, color: _forest),
                      for (final kind in kinds)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: Icon(Icons.circle, size: 5, color: kind.color),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _agenda(List<CalendarEntry> entries) {
    final weekday = '월화수목금토일'[_selected.weekday - 1];
    return Card(
      margin: EdgeInsets.zero,
      elevation: 2,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_selected.month}월 ${_selected.day}일 ($weekday)',
                  style: const TextStyle(
                    color: _forest,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('메모 추가'),
                ),
              ],
            ),
            if (widget.attendance.contains(calendarDayKey(_selected)))
              const Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: Icon(Icons.check_circle_outline, color: _forest),
                  label: Text('출석 완료'),
                ),
              ),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('등록된 일정이 없어요.'),
              ),
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: entry.kind.color.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Icon(entry.kind.icon, color: entry.kind.color),
                    title: Text(entry.title),
                    subtitle: Text(
                      [
                        [
                          entry.kind.label,
                          entry.details,
                        ].where((part) => part.isNotEmpty).join(' · '),
                        if (entry.note.isNotEmpty) entry.note,
                      ].join('\n'),
                    ),
                    trailing: entry.kind.isMyPageEntry
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap: entry.kind.isMyPageEntry ? null : () => _edit(entry),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return TextButton(
          onPressed: () => setState(() => _loading = widget.calendar.load()),
          child: const Text('달력을 불러오지 못했어요. 다시 시도'),
        );
      }
      return ListenableBuilder(
        listenable: widget.calendar,
        builder: (context, _) {
          final today = DateUtils.dateOnly(DateTime.now());
          final days = <String, List<CalendarEntry>>{};
          for (final entry in [
            ...widget.calendar.entries,
            ...widget.practice,
          ]) {
            (days[calendarDayKey(entry.day)] ??= []).add(entry);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_selected != today)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _select(today),
                    icon: const Icon(Icons.today_outlined),
                    label: const Text('오늘'),
                  ),
                ),
              _monthCard(days, today),
              const SizedBox(height: 14),
              _agenda(days[calendarDayKey(_selected)] ?? const []),
            ],
          );
        },
      );
    },
  );
}

class _CalendarEditor extends StatefulWidget {
  const _CalendarEditor({
    required this.calendar,
    required this.day,
    this.entry,
  });

  final RallyCalendar calendar;
  final DateTime day;
  final CalendarEntry? entry;

  @override
  State<_CalendarEditor> createState() => _CalendarEditorState();
}

class _CalendarEditorState extends State<_CalendarEditor> {
  final _form = GlobalKey<FormState>();
  late DateTime _day = widget.day;
  late String _title = widget.entry?.title ?? '';
  late String _note = widget.entry?.note ?? '';
  late String _details = widget.entry?.details ?? '';
  bool _busy = false;
  String? _error;

  Future<void> _pickDay() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: '일정 날짜 선택',
      confirmText: '선택',
      cancelText: '취소',
    );
    if (day != null && mounted) setState(() => _day = day);
  }

  Future<void> _apply(Future<void> Function() action, DateTime result) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context, result);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '변경사항을 저장하지 못했어요. 다시 시도해 주세요.';
      });
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final entry = widget.entry;
    _apply(
      () => widget.calendar.save(
        CalendarEntry(
          id: entry?.id ?? 'memo:${DateTime.now().microsecondsSinceEpoch}',
          kind: entry?.kind ?? CalendarKind.memo,
          day: _day,
          title: _title.trim(),
          details: _details.trim(),
          note: _note.trim(),
        ),
      ),
      _day,
    );
  }

  Future<void> _delete() async {
    final entry = widget.entry!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('달력에서 삭제할까요?'),
        content: Text(entry.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _apply(() => widget.calendar.remove(entry.id), widget.day);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final linked = entry != null && entry.kind != CalendarKind.memo;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(entry == null ? '메모 추가' : '${entry.kind.label} 수정'),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (linked) ...[
                const Text('수정과 삭제는 개인 달력에만 적용됩니다.'),

                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickDay,
                icon: const Icon(Icons.event_outlined),
                label: Text(calendarDayKey(_day)),
              ),
              const SizedBox(height: 8),
              TextFormField(
                enabled: !_busy,
                initialValue: _title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: '제목'),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? '제목을 입력해 주세요.' : null,
                onChanged: (value) => _title = value,
              ),
              if (linked)
                TextFormField(
                  enabled: !_busy,
                  initialValue: _details,
                  maxLength: 150,
                  decoration: const InputDecoration(labelText: '시간 · 장소'),
                  onChanged: (value) => _details = value,
                ),
              TextFormField(
                enabled: !_busy,
                initialValue: _note,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(labelText: '메모'),
                onChanged: (value) => _note = value,
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          if (entry != null)
            TextButton(
              onPressed: _busy ? null : _delete,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('삭제'),
            ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('저장'),
          ),
        ],
      ),
    );
  }
}
