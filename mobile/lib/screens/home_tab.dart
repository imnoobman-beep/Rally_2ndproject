import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../services/home_platform.dart'
    if (dart.library.js_interop) '../services/home_platform_web.dart'
    as platform;

import '../services/auth_service.dart';

class HomeTab extends StatefulWidget {
  final bool guest;
  const HomeTab({super.key, this.guest = false});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const forest = Color(0xff123e2c);
  int index = 0;
  late Future<List<dynamic>> news = fetchNews();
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

  Future<void> openArticle(String? url) async {
    final uri = Uri.tryParse(url ?? '');
    try {
      if (uri != null &&
          ['https', 'http'].contains(uri.scheme) &&
          uri.host.isNotEmpty &&
          await platform.openArticle(uri)) {
        return;
      }
    } catch (_) {
      // The device may not have a browser.
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('기사 링크를 열 수 없어요.')));
    }
  }

  Future<List<dynamic>> fetchNews() async {
    final response = await http
        .get(Uri.parse('http://localhost:8080/rally-mvc/api/news'))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw Exception('news');
    return jsonDecode(utf8.decode(response.bodyBytes)) as List;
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
      else if (index == 0 && widget.guest)
        const Text('로그인하면 최근 배드민턴 소식을 볼 수 있어요.')
      else if (index == 0) ...[
        Row(
          children: [
            const Expanded(
              child: Text(
                '최근 배드민턴 소식',
                style: TextStyle(
                  color: forest,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: '새로고침',
              onPressed: () => setState(() => news = fetchNews()),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        FutureBuilder<List<dynamic>>(
          future: news,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return const Text('소식을 불러오지 못했어요. 새로고침해 주세요.');
            }
            final items = snapshot.data ?? [];
            if (items.isEmpty) return const Text('새로 올라온 기사가 없습니다.');
            return Column(
              children: [
                for (final item in items)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 7),
                    title: Text(
                      item['title'],
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text("${item['source']} · ${item['date']}"),
                    trailing: const Icon(Icons.north_east, size: 18),
                    onTap: () => openArticle(item['url']),
                  ),
              ],
            );
          },
        ),
      ],
      const SizedBox(height: 76),
    ],
  );
}
