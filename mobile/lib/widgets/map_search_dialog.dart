import 'package:material_ui/material_ui.dart';

import 'package:web/web.dart' as web;

import '../services/match_api.dart';

class MapSearchDialog extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final String initialVenueType;
  final bool preview;

  const MapSearchDialog({
    super.key,
    required this.forestColor,
    required this.limeColor,
    this.initialVenueType = '전체',
    this.preview = false,
  });

  @override
  State<MapSearchDialog> createState() => _MapSearchDialogState();
}

class _MapSearchDialogState extends State<MapSearchDialog> {
  final TextEditingController _ctrl = TextEditingController();
  late String _venueType;
  List<dynamic> _results = [];
  int _request = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _venueType = widget.initialVenueType;
    _search();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _loading = true);
    final query = _ctrl.text.trim();
    final request = ++_request;
    final list = await MatchApi.searchPlaces(query, venueType: _venueType);
    if (mounted && request == _request) {
      setState(() {
        _results = list;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xfff7f6f0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 540),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '시설 검색',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: widget.forestColor,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['전체', '체육관', '학교', '운동장', '기타'].map((v) {
                    final selected = _venueType == v;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(v),
                        selected: selected,
                        selectedColor: widget.limeColor,
                        onSelected: (_) {
                          setState(() => _venueType = v);
                          _search();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      decoration: const InputDecoration(
                        hintText: '지역 또는 시설명 입력...',
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.forestColor,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _search,
                    child: const Text('검색'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _results.isEmpty
                    ? const Center(child: Text('검색 결과가 없습니다.'))
                    : ListView.separated(
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final item = _results[idx];
                          final name = (item['place_name'] ?? '').toString();
                          final addr = (item['address_name'] ?? '').toString();
                          final vType = (item['venue_type'] ?? '체육관')
                              .toString();
                          void openMap() {
                            final url = Uri.tryParse(
                              item['place_url']?.toString() ?? '',
                            );
                            final href =
                                url != null &&
                                    [
                                      'place.map.kakao.com',
                                      'map.kakao.com',
                                    ].contains(url.host)
                                ? url.replace(scheme: 'https').toString()
                                : 'https://map.kakao.com/link/search/${Uri.encodeComponent('$name $addr')}';
                            web.window.open(
                              href,
                              '_blank',
                              'noopener,noreferrer',
                            );
                          }

                          return ListTile(
                            title: Text(
                              '$name [$vType]',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: widget.forestColor,
                              ),
                            ),
                            subtitle: Text(addr),
                            trailing: IconButton(
                              tooltip: '카카오맵에서 보기',
                              icon: const Icon(Icons.map_outlined),
                              onPressed: openMap,
                            ),
                            onTap: widget.preview
                                ? openMap
                                : () {
                                    Navigator.pop(context, {
                                      'name': name,
                                      'address': addr,
                                      'venueType': vType,
                                      'lat': double.tryParse(
                                        '${item['y'] ?? ''}',
                                      ),
                                      'lng': double.tryParse(
                                        '${item['x'] ?? ''}',
                                      ),
                                    });
                                  },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
