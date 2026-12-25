import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';
import '../services/rally_calendar.dart';
import '../theme.dart';

/// 홈 맨 위에 보여줄 가장 가까운 일정입니다.
class NextMatch {
  const NextMatch({
    required this.startsAt,
    required this.hasTime,
    required this.title,
    this.place = '',
    this.people,
  });

  final DateTime startsAt;
  final bool hasTime;
  final String title, place;
  final int? people;

  static final _time = RegExp(r'(\d{1,2}):(\d{2})');

  static ({DateTime at, bool hasTime}) _start(DateTime day, String text) {
    final time = _time.firstMatch(text);
    return time == null
        ? (at: DateTime(day.year, day.month, day.day), hasTime: false)
        : (
            at: DateTime(
              day.year,
              day.month,
              day.day,
              int.parse(time.group(1)!),
              int.parse(time.group(2)!),
            ),
            hasTime: true,
          );
  }

  /// 서버의 경기와 개인 달력을 합쳐 아직 시작하지 않은 첫 일정을 고릅니다.
  static NextMatch? pick({
    required Iterable<dynamic> matches,
    required Iterable<CalendarEntry> entries,
    required String memberId,
    required DateTime now,
  }) {
    final found = <NextMatch>[];
    final serverIds = <String>{};
    for (final match in matches.whereType<Map>()) {
      serverIds.add('match:${match['id']}');
      if (match['status'] == 'COMPLETED') continue;
      if (match['hostId'] != memberId && match['joined'] != true) continue;
      final raw = '${match['matchDate'] ?? ''}';
      if (raw.length < 10) continue;
      final day = DateTime.tryParse(raw.substring(0, 10));
      if (day == null) continue;
      final start = _start(day, raw.substring(10));
      found.add(
        NextMatch(
          startsAt: start.at,
          hasTime: start.hasTime,
          title: '${match['title'] ?? '경기'}',
          place: '${match['locationName'] ?? ''}',
          people: (match['participantCount'] as num?)?.toInt(),
        ),
      );
    }
    for (final entry in entries) {
      if (serverIds.contains(entry.id)) continue;
      if (entry.kind != CalendarKind.hosted &&
          entry.kind != CalendarKind.joined &&
          entry.kind != CalendarKind.group) {
        continue;
      }
      final start = _start(entry.day, entry.details);
      found.add(
        NextMatch(
          startsAt: start.at,
          hasTime: start.hasTime,
          title: entry.title,
          place: entry.details
              .split(' · ')
              .skip(start.hasTime ? 1 : 0)
              .join(' · '),
        ),
      );
    }
    final today = DateUtils.dateOnly(now);
    found
      ..removeWhere(
        (item) => item.startsAt.isBefore(item.hasTime ? now : today),
      )
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return found.firstOrNull;
  }
}

String homeDay(DateTime value, DateTime now) {
  final days = DateUtils.dateOnly(value).difference(DateUtils.dateOnly(now));
  return switch ((days.inHours / 24).round()) {
    0 => '오늘',
    1 => '내일',
    _ => '${value.month}월 ${value.day}일 ${'월화수목금토일'[value.weekday - 1]}요일',
  };
}

String homeTime(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final minute = value.minute == 0 ? '' : ' ${value.minute}분';
  return '${value.hour < 12 ? '오전' : '오후'} $hour시$minute';
}

class HomeNextMatch extends StatefulWidget {
  const HomeNextMatch({
    super.key,
    required this.calendar,
    required this.guest,
    required this.memberId,
    required this.active,
    required this.onOpenMatches,
    required this.onFindPeople,
  });

  final RallyCalendar calendar;
  final bool guest, active;
  final String memberId;
  final VoidCallback onOpenMatches, onFindPeople;

  @override
  State<HomeNextMatch> createState() => _HomeNextMatchState();
}

class _HomeNextMatchState extends State<HomeNextMatch> {
  List<dynamic> _matches = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HomeNextMatch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load();
  }

  Future<void> _load() async {
    try {
      await widget.calendar.load();
    } catch (_) {
      // 달력을 읽지 못해도 서버의 경기는 보여줍니다.
    }
    final matches = widget.guest
        ? const <dynamic>[]
        : await MatchApi.fetchMatches(memberId: widget.memberId);
    if (!mounted) return;
    setState(() {
      _matches = matches;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.calendar,
    builder: (context, _) {
      final now = DateTime.now();
      final next = NextMatch.pick(
        matches: _matches,
        entries: widget.calendar.entries,
        memberId: widget.memberId,
        now: now,
      );
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Stack(
          children: [
            Positioned(
              right: 8,
              top: 8,
              child: ExcludeSemantics(
                child: Image.asset('assets/home-racket.png', width: 104),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 96),
                    child: next == null ? _empty() : _summary(next, now),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: next == null
                              ? widget.onFindPeople
                              : widget.onOpenMatches,
                          child: Text(next == null ? '모집 둘러보기' : '경기 보기'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: RallyColors.accentSoft,
                            foregroundColor: const Color(0xff1b45cc),
                          ),
                          onPressed: next == null
                              ? widget.onOpenMatches
                              : widget.onFindPeople,
                          child: Text(next == null ? '경기 만들기' : '사람 구하기'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _empty() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _loading ? '일정을 확인하고 있어요' : '예정된 경기가 없어요',
        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      const Text(
        '참가할 모집을 찾거나 직접 경기를 만들어 보세요.',
        style: TextStyle(fontSize: 14, color: RallyColors.muted),
      ),
    ],
  );

  Widget _summary(NextMatch next, DateTime now) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        '다음 경기',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: RallyColors.accent,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        next.hasTime
            ? '${homeDay(next.startsAt, now)} ${homeTime(next.startsAt)}'
            : homeDay(next.startsAt, now),
        style: const TextStyle(
          fontSize: 23,
          height: 1.3,
          fontWeight: FontWeight.w700,
          letterSpacing: -.5,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        next.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      if (next.place.isNotEmpty || next.people != null)
        Text(
          [
            if (next.place.isNotEmpty) next.place,
            if (next.people != null) '${next.people}명 참여',
          ].join(', '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, color: RallyColors.muted),
        ),
    ],
  );
}
