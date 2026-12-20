import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../services/home_platform.dart'
    if (dart.library.js_interop) '../services/home_platform_web.dart'
    as platform;

import '../services/auth_service.dart';
import '../widgets/home_news.dart';

class HomeTab extends StatefulWidget {
  final bool guest;
  const HomeTab({super.key, this.guest = false});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const forest = Color(0xff123e2c);
  int index = 0;
  late final String storageKey = widget.guest
      ? 'rally.guest.attendance'
      : 'rally.attendance.${AuthService.currentId}';
  final checked = <String>{};
  DateTime month = DateTime.now();
  bool saving = false;
  late Future<void> attendance = readAttendance();

  Future<void> readAttendance() async {
    final raw = await platform.readDays(storageKey);
    if (raw != null) checked.addAll((jsonDecode(raw) as List).cast<String>());
  }

  String dayKey(DateTime d) => d.toIso8601String().split('T').first;

  Future<void> attend() async {
    setState(() => saving = true);
    final today = DateTime.now();
    final updated = {...checked, dayKey(today)};
    try {
      await platform.writeDays(storageKey, jsonEncode(updated.toList()));
      if (!mounted) return;
      setState(() {
        checked.add(dayKey(today));
        month = today;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('출석을 저장하지 못했어요.')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget calendar() {
    final now = DateTime.now();
    final first = DateTime(month.year, month.month);
    final next = DateTime(month.year, month.month + 1);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday % 7;
    final total = checked
        .where((d) => d.startsWith(dayKey(first).substring(0, 7)))
        .length;
    final done = checked.contains(dayKey(now));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '이전 달',
              onPressed: () =>
                  setState(() => month = DateTime(month.year, month.month - 1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${month.year}년 ${month.month}월 · 출석 $total일',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: '다음 달',
              onPressed: next.isAfter(now)
                  ? null
                  : () => setState(() => month = next),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final d in '일월화수목금토'.split(''))
              Expanded(child: Center(child: Text(d))),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            crossAxisSpacing: 5,
            mainAxisSpacing: 5,
          ),
          itemCount: offset + count,
          itemBuilder: (_, i) {
            if (i < offset) return const SizedBox.shrink();
            final d = DateTime(month.year, month.month, i - offset + 1);
            final marked = checked.contains(dayKey(d));
            return Semantics(
              label: marked ? '출석' : '',
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: marked
                      ? forest
                      : d.isAfter(now)
                      ? Colors.transparent
                      : const Color(0xffeeeedd),
                  borderRadius: BorderRadius.circular(7),
                  border: dayKey(d) == dayKey(now)
                      ? Border.all(color: forest, width: 2)
                      : null,
                ),
                child: Text(
                  '${d.day}',
                  style: TextStyle(
                    color: marked
                        ? Colors.white
                        : d.isAfter(now)
                        ? Colors.black38
                        : forest,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: done || saving ? null : attend,
          icon: const Icon(Icons.check),
          label: Text(done ? '오늘 출석 완료' : '오늘 출석하기'),
        ),
        const Text(
          '출석 기록은 이 브라우저에 저장됩니다.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (final (i, name) in ['소식', '영상', '달력'].indexed)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => index = i),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: index == i ? forest : Colors.black12,
                        width: index == i ? 3 : 1,
                      ),
                    ),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: index == i ? forest : Colors.black54,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 20),
      if (index == 2)
        FutureBuilder<void>(
          future: attendance,
          builder: (_, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => attendance = readAttendance()),
                child: const Text('출석 기록을 읽지 못했어요. 다시 시도'),
              );
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return const Text('출석 기록을 불러오는 중…');
            }
            return calendar();
          },
        )
      else if (index == 0)
        const HomeNews(),
      const SizedBox(height: 76),
    ],
  );
}
