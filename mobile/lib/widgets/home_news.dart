import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../services/home_platform.dart'
    if (dart.library.js_interop) '../services/home_platform_web.dart'
    as platform;

class HomeNews extends StatefulWidget {
  const HomeNews({super.key});

  @override
  State<HomeNews> createState() => _HomeNewsState();
}

class _HomeNewsState extends State<HomeNews> {
  static const forest = Color(0xff123e2c);
  static const configuredApi = String.fromEnvironment('RALLY_API_BASE_URL');

  String get api {
    if (configuredApi.isNotEmpty) return configuredApi;
    final host =
        !kIsWeb && kDebugMode && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : 'localhost';
    return 'http://$host:8080/rally-mvc/api';
  }

  static const viewsKey = 'rally.news.views.v1';
  static const guides = <Map<String, String>>[
    {
      'id': 'court',
      'category': '생활체육 가이드',
      'title': '우리 동네 배드민턴 코트 찾기',
      'source': 'Rally',
      'body':
          '시·군·구 체육시설 홈페이지에서 코트 위치와 운영시간을 확인해 보세요. '
          '예약이 필요한 시설은 입장 가능한 인원, 실내화 규정, 대관 시간을 함께 확인하면 좋아요.',
    },
    {
      'id': 'video',
      'category': '생활체육 가이드',
      'title': '배드민턴 경기 영상 촬영하기',
      'source': 'Rally',
      'body':
          '촬영 전에 참가자에게 동의를 받고, 코트 뒤쪽에서 네 모서리가 프레임에 들어오게 카메라를 고정하세요. '
          '짧게 시험 촬영한 다음 Rally 영상분석에서 코트가 잘 보이는지 확인해 보세요.',
    },
    {
      'id': 'meet',
      'category': '생활체육 가이드',
      'title': '첫 배드민턴 모임에 참여하기',
      'source': 'Rally',
      'body':
          '모임 탭에서 내 일정과 실력에 맞는 모집 글을 찾아보세요. '
          '참가 전에 집합 장소와 준비물, 참가비, 셔틀콕 준비 여부를 확인하면 편하게 시작할 수 있어요.',
    },
  ];

  final views = <String, int>{};
  List<Map<String, String>> articles = const [];
  bool popular = false;
  bool loading = true;
  bool refreshFailed = false;
  late final Future<void> savedViews;

  @override
  void initState() {
    super.initState();
    savedViews = readViews();
    refresh();
  }

  Future<void> readViews() async {
    try {
      final raw = await platform.readDays(viewsKey);
      if (raw == null || !mounted) return;
      final stored = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        for (final entry in stored.entries) {
          if (entry.value is int) {
            views.update(
              entry.key,
              (count) => count + (entry.value as int),
              ifAbsent: () => entry.value as int,
            );
          }
        }
      });
    } catch (_) {
      // News remains available if local storage is unavailable.
    }
  }

  Future<void> refresh() async {
    setState(() => loading = true);
    try {
      final response = await http
          .get(Uri.parse('$api/news'))
          .timeout(const Duration(seconds: 16));
      if (response.statusCode != 200) throw StateError('News unavailable');
      final items = (jsonDecode(utf8.decode(response.bodyBytes)) as List)
          .whereType<Map<String, dynamic>>()
          .map((item) => item.map((key, value) => MapEntry(key, '$value')))
          .where((item) => (item['title'] ?? '').isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        if (items.isNotEmpty) articles = items;
        refreshFailed = items.isEmpty;
      });
    } catch (_) {
      if (mounted) setState(() => refreshFailed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String id(Map<String, String> item) => item['url'] ?? item['id']!;

  String metadata(Map<String, String> item) => [
    item['category'] ?? '배드민턴',
    item['source'],
    item['date'],
  ].whereType<String>().where((part) => part.isNotEmpty).join(' · ');

  Future<void> showDetail(Map<String, String> item) async {
    final itemId = id(item);
    setState(() => views[itemId] = (views[itemId] ?? 0) + 1);
    saveViews();

    final url = Uri.tryParse(item['url'] ?? '');
    final hasLink = url != null && url.scheme == 'https' && url.host.isNotEmpty;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('소식 상세')),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(metadata(item), style: const TextStyle(color: forest)),
              const SizedBox(height: 12),
              Text(
                item['title']!,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 20),
              Text(item['body'] ?? '기사 전문은 아래 버튼으로 원문에서 볼 수 있어요.'),
              if (hasLink) ...[
                const SizedBox(height: 24),
                FilledButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('기사 원문 보기'),
                  onPressed: () async {
                    try {
                      if (await platform.openArticle(url)) return;
                    } catch (_) {
                      // Show feedback below if the browser could not open.
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('기사 링크를 열 수 없어요.')),
                      );
                    }
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> saveViews() async {
    await savedViews;
    try {
      await platform.writeDays(viewsKey, jsonEncode(views));
    } catch (_) {
      // Keep the count for this session if storage is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = [...(articles.isEmpty ? guides : articles)];
    items.sort((a, b) {
      if (popular) {
        final byViews = (views[id(b)] ?? 0).compareTo(views[id(a)] ?? 0);
        if (byViews != 0) return byViews;
      }
      return (b['date'] ?? '').compareTo(a['date'] ?? '');
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                '최근 소식',
                style: TextStyle(
                  color: forest,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: '소식 새로고침',
              onPressed: loading ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('최신순'),
              selected: !popular,
              onSelected: (_) => setState(() => popular = false),
            ),
            ChoiceChip(
              label: const Text('인기순'),
              selected: popular,
              onSelected: (_) => setState(() => popular = true),
            ),
          ],
        ),
        if (loading) const LinearProgressIndicator(),
        if (refreshFailed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              articles.isEmpty
                  ? '뉴스를 불러오지 못해 생활체육 가이드를 표시합니다.'
                  : '새 소식을 불러오지 못해 이전 목록을 표시합니다.',
            ),
          ),
        if (popular)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('이 기기에서 상세를 많이 열어본 순'),
          ),
        const SizedBox(height: 8),
        for (final item in items)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              title: Text(
                item['title']!,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(metadata(item)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDetail(item),
            ),
          ),
      ],
    );
  }
}
