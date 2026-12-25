import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'home_platform.dart'
    if (dart.library.js_interop) 'home_platform_web.dart'
    as platform;

enum CalendarKind {
  hosted('등록 경기'),
  joined('참가 경기'),
  memo('메모'),
  practice('개인 연습'),
  plan('목표·참가 예정'),
  tournament('대회 참가 기록'),
  group('모임 일정');

  const CalendarKind(this.label);
  final String label;
}

String calendarDayKey(DateTime day) => day.toIso8601String().split('T').first;

class CalendarEntry {
  const CalendarEntry({
    required this.id,
    required this.kind,
    required this.day,
    required this.title,
    this.details = '',
    this.note = '',
  });

  factory CalendarEntry.fromJson(Map<String, dynamic> json) => CalendarEntry(
    id: json['id'] as String,
    kind: CalendarKind.values.byName(json['kind'] as String),
    day: DateTime.parse(json['day'] as String),
    title: json['title'] as String,
    details: json['details'] as String? ?? '',
    note: json['note'] as String? ?? '',
  );

  final String id;
  final CalendarKind kind;
  final DateTime day;
  final String title;
  final String details;
  final String note;

  Map<String, String> toJson() => {
    'id': id,
    'kind': kind.name,
    'day': calendarDayKey(day),
    'title': title,
    'details': details,
    'note': note,
  };
}

class RallyCalendar extends ChangeNotifier {
  RallyCalendar({required bool guest, required String memberId})
    : practiceMemberId = guest ? '' : memberId,
      _key = guest ? 'rally.calendar.guest' : 'rally.calendar.member.$memberId',
      _attendanceKey = guest
          ? 'rally.guest.attendance'
          : 'rally.attendance.$memberId';

  final String practiceMemberId;
  final String _key;
  final String _attendanceKey;
  final Set<String> _attendance = {};
  Future<void>? _attendanceLoad;
  bool _savingAttendance = false;

  Set<String> get attendance => Set.unmodifiable(_attendance);
  bool get savingAttendance => _savingAttendance;

  Future<void> loadAttendance() => _attendanceLoad ??= _readAttendance();

  Future<void> _readAttendance() async {
    try {
      final raw = await platform.readDays(_attendanceKey);
      if (raw != null) {
        _attendance.addAll((jsonDecode(raw) as List).cast<String>());
      }
    } catch (_) {
      _attendanceLoad = null;
      rethrow;
    }
  }

  Future<void> attendToday() async {
    if (_savingAttendance) return;
    _savingAttendance = true;
    if (!_disposed) notifyListeners();
    try {
      await loadAttendance();
      final day = calendarDayKey(DateTime.now());
      if (_attendance.contains(day)) return;
      await platform.writeDays(
        _attendanceKey,
        jsonEncode([..._attendance, day]),
      );
      _attendance.add(day);
    } finally {
      _savingAttendance = false;
      if (!_disposed) notifyListeners();
    }
  }

  Map<String, CalendarEntry> _entries = {};
  Future<void>? _load;
  Future<void> _pending = Future.value();
  bool _disposed = false;

  Iterable<CalendarEntry> get entries => _entries.values;

  Future<void> load() => _load ??= _read();

  Future<void> _read() async {
    try {
      final raw = await platform.readDays(_key);
      if (raw == null) return;
      final entries = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      _entries = {
        for (final entry in entries)
          entry['id'] as String: CalendarEntry.fromJson(entry),
      };
    } catch (_) {
      _load = null;
      rethrow;
    }
  }

  Future<void> save(CalendarEntry entry) =>
      _change((entries) => entries[entry.id] = entry);

  Future<void> remove(String id) {
    return _change((entries) => entries.remove(id));
  }

  Future<void> _change(void Function(Map<String, CalendarEntry>) change) {
    final write = _pending.then((_) async {
      await load();
      final updated = {..._entries};
      change(updated);
      if (mapEquals(updated, _entries)) return;
      await platform.writeDays(_key, jsonEncode(updated.values.toList()));
      _entries = updated;
      if (!_disposed) notifyListeners();
    });
    _pending = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  Future<void> addMatch(int id, Map<String, dynamic> match, CalendarKind kind) {
    final rawDate = match['matchDate'] as String;
    final day = DateTime.parse(rawDate.substring(0, 10));
    final entry = CalendarEntry(
      id: 'match:$id',
      kind: kind,
      day: day,
      title: match['title'] as String,
      details: [
        if (rawDate.length > 10)
          rawDate.substring(10).replaceFirst('T', ' ').trim(),
        if ((match['locationName'] ?? '').toString().isNotEmpty)
          match['locationName'].toString(),
      ].join(' · '),
    );
    return _change((entries) => entries.putIfAbsent(entry.id, () => entry));
  }

  Future<void> removeMatch(int id) => remove('match:$id');

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
