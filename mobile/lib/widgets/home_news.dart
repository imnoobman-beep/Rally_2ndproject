import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'dart:convert';

import '../services/api_endpoint.dart';
import 'shuttle_icon.dart';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../services/home_platform.dart'
    if (dart.library.js_interop) '../services/home_platform_web.dart'
    as platform;

class HomeNews extends StatefulWidget {
  const HomeNews({super.key, this.compact = false});

  final bool compact;

  @override
  State<HomeNews> createState() => _HomeNewsState();
}

class _HomeNewsState extends State<HomeNews> {
  static const forest = RallyDesign.green;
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
          .get(Uri.parse('$rallyApi/news'))
          .timeout(const Duration(seconds: 16));
      if (response.statusCode != 200) throw StateError('News unavailable');
      final items = (jsonDecode(utf8.decode(response.bodyBytes)) as List)
          .whereType<Map<String, dynamic>>()
          .map(
            (item) => item.map(
              (key, value) => MapEntry(
                key,
                value?.toString().replaceAll('&apos;', "'") ?? '',
              ),
            ),
          )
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
    final body = item['body']?.trim() ?? '';
    final author = item['author']?.trim() ?? '';
    if (body.isEmpty && hasLink) {
      await _openOriginal(context, url);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('소식 상세')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
                  children: [
                    Text(
                      metadata(item),
                      style: const TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.detailSize,
                        fontWeight: AppText.detailWeight,
                        color: forest,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      item['title']!,
                      style: const TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.titleSize,
                        fontWeight: AppText.titleWeight,
                        height: 1.35,
                      ),
                    ),
                    if (author.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        author,
                        style: const TextStyle(color: RallyDesign.muted),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        color: RallyDesign.raised,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hasLink) ...[
                            const Text(
                              '기사 미리보기',
                              style: TextStyle(
                                fontFamily: AppText.family,
                                fontSize: AppText.subtitleSize,
                                fontWeight: AppText.subtitleWeight,
                                color: forest,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          SelectableText(
                            body.replaceAllMapped(
                              RegExp(r'다\.\s*(?=[가-힣A-Za-z0-9“‘])'),
                              (_) => '다.\n\n',
                            ),
                            style: const TextStyle(
                              fontFamily: AppText.family,
                              fontSize: AppText.detailSize,
                              fontWeight: AppText.detailWeight,
                              height: 1.65,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasLink) ...[
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('기사 원문 보기'),
                        onPressed: () => _openOriginal(context, url),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openOriginal(BuildContext context, Uri url) async {
    try {
      if (await platform.openArticle(url)) return;
    } catch (_) {
      // The device may have no browser.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('기사 링크를 열 수 없어요.')));
    }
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
            if (!widget.compact)
              const Expanded(
                child: Text(
                  '최근 소식',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.subtitleSize,
                    fontWeight: AppText.subtitleWeight,
                    color: forest,
                  ),
                ),
              ),
            for (final sortByViews in [false, true])
              TextButton(
                onPressed: () => setState(() => popular = sortByViews),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  foregroundColor: popular == sortByViews
                      ? forest
                      : RallyDesign.muted,
                ),
                child: Semantics(
                  selected: popular == sortByViews,
                  child: Text(
                    sortByViews ? '인기순' : '최신순',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.itemSize,
                      fontWeight: AppText.itemWeight,
                    ),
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
        for (final (index, item) in items.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: widget.compact ? 10 : 24),
            child: widget.compact
                ? _articleRow(item, index)
                : _articlePost(item, index),
          ),
      ],
    );
  }

  Widget _articleRow(Map<String, String> item, int index) {
    final date = item['date'] ?? '';
    final source = item['source'] ?? 'Rally';
    final description = [source, if (date.isNotEmpty) date].join(' · ');
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 66,
                  height: 66,
                  child: _NewsArt(index: index),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item['title']!, style: AppText.item),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: AppText.detail.copyWith(color: RallyDesign.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _articlePost(Map<String, String> item, int index) {
    final date = item['date'] ?? '';
    final source = item['source'] ?? 'Rally';
    final category = item['category'] ?? '배드민턴';
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showDetail(item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      source,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.itemSize,
                        fontWeight: AppText.itemWeight,
                        color: forest,
                      ),
                    ),
                  ),
                  Text(
                    date.length >= 16
                        ? date.substring(5, 16).replaceFirst('-', '.')
                        : date,
                    style: const TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.detailSize,
                      fontWeight: AppText.detailWeight,
                      color: RallyDesign.muted,
                    ),
                  ),
                ],
              ),
            ),
            AspectRatio(
              aspectRatio: 2, // 정사각형 높이의 절반
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _NewsArt(index: index),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x00051612),
                            Color(0x66051612),
                            Color(0xf5051612),
                          ],
                          stops: [0.18, 0.48, 1],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppText.family,
                              fontSize: AppText.subtitleSize,
                              fontWeight: AppText.subtitleWeight,
                              color: Color(0xffd5f347),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Flexible(
                            flex: 2,
                            fit: FlexFit.loose,
                            child: Text(
                              item['title']!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppText.family,
                                fontSize: AppText.subtitleSize,
                                fontWeight: AppText.subtitleWeight,
                                height: 1.3,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Row(
                            children: [
                              Text(
                                '상세 보기',
                                style: TextStyle(
                                  fontFamily: AppText.family,
                                  fontSize: AppText.itemSize,
                                  fontWeight: AppText.itemWeight,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(
                                Icons.arrow_forward,
                                color: Colors.white,
                                size: 16,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewsArt extends StatelessWidget {
  final int index;
  const _NewsArt({required this.index});

  @override
  Widget build(BuildContext context) {
    const colors = [
      Color(0xff297668),
      Color(0xff315788),
      Color(0xff905539),
      Color(0xff556c32),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(color: colors[index % colors.length]),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Transform.rotate(
            angle: index.isEven ? -.42 : .42,
            child: Transform.scale(
              scale: 1.45,
              child: CustomPaint(painter: _CourtLines()),
            ),
          ),
          Align(
            alignment: Alignment(index.isEven ? .85 : .45, -.8),
            child: Transform.rotate(
              angle: index * .67 + .4,
              child: const ShuttleIcon(size: 76),
            ),
          ),
        ],
      ),
    );
  }
}

class _CourtLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x55ffffff)
      ..strokeWidth = 2;
    final width = size.width;
    final height = size.height;
    for (final x in [.15, .21, .79, .85]) {
      canvas.drawLine(Offset(width * x, 0), Offset(width * x, height), paint);
    }
    for (final y in [.26, .5, .74]) {
      canvas.drawLine(
        Offset(width * .15, height * y),
        Offset(width * .85, height * y),
        paint,
      );
    }
    canvas.drawLine(
      Offset(width * .5, 0),
      Offset(width * .5, height * .26),
      paint,
    );
    canvas.drawLine(
      Offset(width * .5, height * .74),
      Offset(width * .5, height),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CourtLines oldDelegate) => false;
}
