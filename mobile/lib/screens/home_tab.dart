import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../services/auth_service.dart';

class HomeTab extends StatefulWidget {
  final VoidCallback onVideo;
  const HomeTab({super.key, required this.onVideo});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const forest = Color(0xff123e2c);
  int index = 0;
  late Future<List<dynamic>> news = fetchNews();
  String get storageKey => 'rally.attendance.${AuthService.currentId}';
  late final Set<String> checked = readAttendance();
  DateTime month = DateTime.now();

  Set<String> readAttendance() {
    try {
      final raw = web.window.localStorage.getItem(storageKey);
      if (raw != null) return (jsonDecode(raw) as List).cast<String>().toSet();
    } catch (_) {}
    return {};
  }

  Future<List<dynamic>> fetchNews() async {
    final response = await http
        .get(Uri.parse('http://localhost:8080/rally-mvc/api/news'))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw Exception('news');
    return jsonDecode(utf8.decode(response.bodyBytes)) as List;
  }

  String dayKey(DateTime d) => d.toIso8601String().split('T').first;

  void attend() {
    final today = DateTime.now();
    final updated = {...checked, dayKey(today)};
    try {
      web.window.localStorage.setItem(storageKey, jsonEncode(updated.toList()));
      setState(() {
        checked.add(dayKey(today));
        month = today;
      });
    } catch (_) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('브라우저 저장 권한을 확인해 주세요.')));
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
          onPressed: done ? null : attend,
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
                onTap: () {
                  if (i == 1) {
                    widget.onVideo();
                  } else {
                    setState(() => index = i);
                  }
                },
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
        calendar()
      else ...[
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
                    onTap: () => web.window.open(
                      item['url'],
                      '_blank',
                      'noopener,noreferrer',
                    ),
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
