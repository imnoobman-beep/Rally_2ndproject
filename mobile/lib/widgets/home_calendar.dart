import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../services/mypage_store.dart';

import '../services/rally_calendar.dart';
import 'glass_popup.dart';
import 'rally_date_calendar.dart';

const _forest = RallyDesign.green;

const noCalendarEntries = '등록된 일정이 없어요.';
const loadingGroupEntries = '모임 일정을 확인하는 중이에요.';
const unreadGroupEntries = '모임 일정을 불러오지 못해 일정이 있는지 확인할 수 없어요.';

extension on CalendarKind {
  bool get isMyPageEntry =>
      this == CalendarKind.practice ||
      this == CalendarKind.plan ||
      this == CalendarKind.tournament;

  Color get color => switch (this) {
    CalendarKind.hosted => _forest,
    CalendarKind.joined => const Color(0xff236987),
    CalendarKind.memo => const Color(0xff965717),
    CalendarKind.practice => const Color(0xff246582),
    CalendarKind.plan => const Color(0xff814883),
    CalendarKind.tournament => const Color(0xff9b532f),
    CalendarKind.group => const Color(0xff517519),
  };

  IconData get icon => switch (this) {
    CalendarKind.hosted => Icons.sports_tennis,
    CalendarKind.joined => Icons.group_outlined,
    CalendarKind.memo => Icons.sticky_note_2_outlined,
    CalendarKind.practice => Icons.edit_note,
    CalendarKind.plan => Icons.flag_outlined,
    CalendarKind.tournament => Icons.emoji_events_outlined,
    CalendarKind.group => Icons.groups_outlined,
  };
}

class RallyCalendarPanel extends StatefulWidget {
  const RallyCalendarPanel({
    super.key,
    required this.calendar,
    this.linkedEntries = const [],
    this.onLinkedEntryTap,
    this.hiddenEntryIds = const {},
    this.emptyText = noCalendarEntries,
  });

  final RallyCalendar calendar;
  final List<CalendarEntry> linkedEntries;
  final ValueChanged<CalendarEntry>? onLinkedEntryTap;
  final Set<String> hiddenEntryIds;
  final String emptyText;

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
    for (final (kind, key) in [
      (CalendarKind.practice, 'practice'),
      (CalendarKind.plan, 'plans'),
      (CalendarKind.tournament, 'events'),
    ]) {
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
              if (kind == CalendarKind.tournament && row['round'] != null)
                '${row['round']}',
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
                linkedEntries: widget.linkedEntries,
                onLinkedEntryTap: widget.onLinkedEntryTap,
                hiddenEntryIds: widget.hiddenEntryIds,
                emptyText: widget.emptyText,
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
                  valueListenable: box.listenable(
                    keys: ['practice', 'plans', 'events'],
                  ),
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
    this.linkedEntries = const [],
    this.onLinkedEntryTap,
    this.hiddenEntryIds = const {},
    this.emptyText = noCalendarEntries,
    this.onAddEntry,
    this.showAttendance = true,
    this.kinds,
    this.newKind = CalendarKind.memo,
  });

  final RallyCalendar calendar;
  final Set<String> attendance;
  final List<CalendarEntry> practice;
  final List<CalendarEntry> linkedEntries;
  final ValueChanged<CalendarEntry>? onLinkedEntryTap;

  /// 다른 항목이 대신 보여 주는 저장된 일정. 지우지 않고 표시만 하지 않습니다.
  final Set<String> hiddenEntryIds;

  /// 고른 날에 보여 줄 일정이 없을 때의 안내. 읽지 못한 것과 없는 것을 구분합니다.
  final String emptyText;
  final ValueChanged<DateTime>? onAddEntry;
  final bool showAttendance;
  final Set<CalendarKind>? kinds;
  final CalendarKind? newKind;
  final Future<void> Function()? onAttend;

  @override
  State<HomeCalendar> createState() => _HomeCalendarState();
}

class _HomeCalendarState extends State<HomeCalendar> {
  DateTime _selected = DateUtils.dateOnly(DateTime.now());
  RallyCalendarView _view = RallyCalendarView.month;
  late Future<void> _loading = widget.calendar.load();

  void _select(DateTime date) => setState(() => _selected = date);

  Future<void> _edit([CalendarEntry? entry]) async {
    final saved = await showCalendarEditor(
      context,
      calendar: widget.calendar,
      day: _selected,
      entry: entry,
      kind: widget.newKind ?? CalendarKind.memo,
    );
    if (saved != null && mounted) _select(saved);
  }

  Widget? _calendarFooter(DateTime today) {
    final labels =
        widget.kinds ??
        const {
          CalendarKind.practice,
          CalendarKind.plan,
          CalendarKind.group,
          CalendarKind.tournament,
        };
    final attended = widget.attendance.contains(calendarDayKey(today));
    if (labels.isEmpty && !widget.showAttendance) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (labels.isNotEmpty)
          Center(
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (final kind in labels)
                  Text(
                    '● ${kind.label}',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.itemSize,
                      fontWeight: AppText.itemWeight,
                      color: kind.color,
                    ),
                  ),
              ],
            ),
          ),
        if (widget.showAttendance) ...[
          const SizedBox(height: 9),
          OutlinedButton(
            onPressed: attended ? null : widget.onAttend,
            child: Text(attended ? '오늘 출석 완료' : '오늘 출석하기'),
          ),
        ],
      ],
    );
  }

  Widget _agenda(List<CalendarEntry> entries) {
    final weekday = '월화수목금토일'[_selected.weekday - 1];
    return Card(
      margin: EdgeInsets.zero,
      elevation: 2,
      color: RallyDesign.surface,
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
                    fontFamily: AppText.family,
                    fontSize: AppText.subtitleSize,
                    fontWeight: AppText.subtitleWeight,
                    color: _forest,
                  ),
                ),
                if (widget.newKind case final kind?)
                  TextButton.icon(
                    onPressed: () {
                      final add = widget.onAddEntry;
                      if (add == null) {
                        _edit();
                      } else {
                        add(_selected);
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: Text('${kind.label} 추가'),
                  ),
              ],
            ),
            if (widget.showAttendance &&
                widget.attendance.contains(calendarDayKey(_selected)))
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('출석 완료'),
              ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(widget.emptyText),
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
                    onTap: widget.linkedEntries.contains(entry)
                        ? () => widget.onLinkedEntryTap?.call(entry)
                        : entry.kind.isMyPageEntry
                        ? null
                        : () => _edit(entry),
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
            ...widget.calendar.entries.where(
              (entry) => !widget.hiddenEntryIds.contains(entry.id),
            ),
            ...widget.practice,
            ...widget.linkedEntries,
          ]) {
            if (widget.kinds != null && !widget.kinds!.contains(entry.kind)) {
              continue;
            }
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
              RallyDateCalendar(
                selectedDay: _selected,
                view: _view,
                onViewSelected: (view) => setState(() => _view = view),
                onNavigate: _select,
                onDaySelected: (day) => setState(() {
                  _selected = day;
                  _view = RallyCalendarView.day;
                }),
                counts: {
                  for (final day in days.entries) day.key: day.value.length,
                },
                markers: {
                  for (final day in days.entries)
                    day.key: {for (final entry in day.value) entry.kind.color},
                },
                attendance: widget.showAttendance
                    ? widget.attendance
                    : const {},
                showAttendanceSummary: widget.showAttendance,
                footer: _calendarFooter(today),
              ),
              const SizedBox(height: 14),
              _agenda(days[calendarDayKey(_selected)] ?? const []),
            ],
          );
        },
      );
    },
  );
}

Future<DateTime?> showCalendarEditor(
  BuildContext context, {
  required RallyCalendar calendar,
  required DateTime day,
  CalendarEntry? entry,
  CalendarKind kind = CalendarKind.memo,
}) => showGlassPopupDialog<DateTime>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _CalendarEditor(calendar: calendar, day: day, entry: entry, kind: kind),
);

class _CalendarEditor extends StatefulWidget {
  const _CalendarEditor({
    required this.calendar,
    required this.day,
    this.entry,
    required this.kind,
  });

  final RallyCalendar calendar;
  final DateTime day;
  final CalendarEntry? entry;
  final CalendarKind kind;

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
          id:
              entry?.id ??
              '${widget.kind.name}:${DateTime.now().microsecondsSinceEpoch}',
          kind: entry?.kind ?? widget.kind,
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
    final confirmed = await showGlassPopupDialog<bool>(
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
    final kind = entry?.kind ?? widget.kind;
    final linked = kind == CalendarKind.hosted || kind == CalendarKind.joined;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text('${kind.label} ${entry == null ? '추가' : '수정'}'),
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
              if (linked || kind == CalendarKind.group)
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
