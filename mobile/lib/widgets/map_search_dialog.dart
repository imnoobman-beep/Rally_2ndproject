import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/match_api.dart';

class MapSearchDialog extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final String initialVenueType;
  final bool preview;

  const MapSearchDialog({
    super.key,
    this.forestColor = const Color(0xff123e2c),
    this.limeColor = const Color(0xffd5f347),
    this.initialVenueType = '전체',
    this.preview = false,
  });

  @override
  State<MapSearchDialog> createState() => _MapSearchDialogState();
}

class _MapSearchDialogState extends State<MapSearchDialog> {
  final MapController _mapController = MapController();
  final TextEditingController _queryCtrl = TextEditingController();

  bool _badmintonOnly = true;
  bool _loading = false;
  int _request = 0;
  late String _venueType;
  LatLng? _myLocation;
  List<dynamic> _results = [];
  Map<String, dynamic>? _picked;

  @override
  void initState() {
    super.initState();
    _venueType = widget.initialVenueType;
    _runSearch(moveMap: false);
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  List<dynamic> _filterBadmintonOnly(List<dynamic> docs) {
    return docs.where((p) {
      final cat = (p['category_name'] ?? '').toString();
      final name = (p['place_name'] ?? '').toString();
      if (cat.contains('스포츠용품') || cat.contains('판매')) return false;
      return cat.contains('체육관') ||
          cat.contains('스포츠시설') ||
          cat.contains('스포츠센터') ||
          cat.contains('배드민턴') ||
          name.contains('배드민턴') ||
          name.contains('체육관') ||
          name.contains('구장');
    }).toList();
  }

  Future<LatLng?> _getCurrentLocation() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('브라우저 위치 권한을 허용해 주세요.')));
        }
        return null;
      }
      final pos = await Geolocator.getCurrentPosition();
      return LatLng(pos.latitude, pos.longitude);
    } catch (e) {
      debugPrint('현재 위치 조회 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('현위치를 확인하지 못했습니다. 위치 권한을 확인해 주세요.')),
        );
      }
      return null;
    }
  }

  Future<void> _runSearch({bool moveMap = true}) async {
    final request = ++_request;
    final venueType = _venueType;
    final badmintonOnly = _badmintonOnly;
    setState(() {
      _loading = true;
      _picked = null;
      _results = [];
    });
    final raw = _queryCtrl.text.trim();

    String keyword;
    if (raw.isEmpty) {
      keyword = badmintonOnly ? '배드민턴' : '체육시설';
    } else if (badmintonOnly && !raw.contains('배드민턴')) {
      keyword = '$raw 배드민턴';
    } else {
      keyword = raw;
    }

    List<dynamic> fetched = [];
    if (raw.isEmpty) {
      final queries = [
        for (final region in ['서울', '경기', '인천', '대전', '대구', '부산', '광주'])
          '$region $keyword',
      ];
      final responses = await Future.wait(
        queries.map((q) => MatchApi.searchPlaces(q, venueType: venueType)),
      );
      final seen = <String>{};
      for (final list in responses) {
        for (final item in list) {
          final id = "${item['place_name']}|${item['x']}|${item['y']}";
          if (seen.add(id)) fetched.add(item);
        }
      }
    } else {
      fetched = await MatchApi.searchPlaces(keyword, venueType: venueType);
    }
    final candidates = badmintonOnly ? _filterBadmintonOnly(fetched) : fetched;
    final filtered = candidates.where((p) {
      final lat = double.tryParse(p['y']?.toString() ?? '');
      final lng = double.tryParse(p['x']?.toString() ?? '');
      return lat != null && lng != null && lat.isFinite && lng.isFinite &&
          lat >= 33 && lat <= 39 && lng >= 124 && lng <= 132;
    }).toList();

    if (!mounted || request != _request) return;
    setState(() {
      _results = filtered;
      _loading = false;
    });

    if (moveMap && raw.isEmpty) {
      _mapController.move(const LatLng(36.3504, 127.7845), 6.8);
    } else if (moveMap && filtered.isNotEmpty) {
      final lat = double.tryParse(filtered.first['y']?.toString() ?? '');
      final lng = double.tryParse(filtered.first['x']?.toString() ?? '');
      if (lat != null && lng != null) {
        _mapController.move(LatLng(lat, lng), raw.isEmpty ? 7.0 : 13.0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final forest = widget.forestColor;
    final lime = widget.limeColor;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '전국 배드민턴장 지도 검색',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: forest,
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
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _queryCtrl,
                      decoration: const InputDecoration(
                        hintText: '지역 또는 구장명 (예: 수원, 강남, 화성)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _runSearch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _runSearch(),
                    child: const Text('검색'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final type in ['전체', '체육관', '학교', '운동장', '기타'])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(type),
                          selected: _venueType == type,
                          selectedColor: lime,
                          onSelected: (_) {
                            if (_venueType == type) return;
                            setState(() => _venueType = type);
                            _runSearch();
                          },
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  FilterChip(
                    label: const Text('배드민턴장'),
                    selected: _badmintonOnly,
                    selectedColor: lime,
                    onSelected: (val) {
                      setState(() => _badmintonOnly = val);
                      _runSearch(moveMap: false);
                    },
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '검색 결과 ${_results.length}곳',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: const MapOptions(
                          initialCenter: LatLng(36.3504, 127.7845),
                          initialZoom: 6.8,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.rally.app',
                          ),
                          MarkerLayer(
                            markers: [
                              if (_myLocation != null)
                                Marker(
                                  point: _myLocation!,
                                  width: 28,
                                  height: 28,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.blue,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 3,
                                      ),
                                    ),
                                  ),
                                ),
                              ..._results.map((p) {
                                final lat = double.tryParse(
                                  p['y']?.toString() ?? '',
                                );
                                final lng = double.tryParse(
                                  p['x']?.toString() ?? '',
                                );
                                if (lat == null || lng == null) return null;
                                final name = (p['place_name'] ?? '').toString();
                                final addr =
                                    (p['road_address_name'] != null &&
                                        p['road_address_name']
                                            .toString()
                                            .isNotEmpty)
                                    ? p['road_address_name']
                                    : (p['address_name'] ?? '');
                                final isSelected = _picked?['lat'] == lat && _picked?['lng'] == lng;

                                return Marker(
                                  point: LatLng(lat, lng),
                                  width: 40,
                                  height: 40,
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _picked = {
                                          'name': name,
                                          'address': addr,
                                          'venueType': p['venue_type'] ?? '체육관',
                                          'lat': lat,
                                          'lng': lng,
                                        };
                                      });
                                      _mapController.move(LatLng(lat, lng), 15);
                                    },
                                    child: Tooltip(
                                      message: name,
                                      child: Icon(
                                        Icons.location_pin,
                                        size: isSelected ? 42 : 34,
                                        color: isSelected ? Colors.red : forest,
                                      ),
                                    ),
                                  ),
                                );
                              }).whereType<Marker>(),
                            ],
                          ),
                        ],
                      ),
                      if (_loading)
                        const Center(child: CircularProgressIndicator()),
                      const Positioned(
                        left: 4,
                        bottom: 4,
                        child: ColoredBox(
                          color: Colors.white70,
                          child: Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 10)),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: FloatingActionButton.small(
                          heroTag: 'my_location_btn',
                          backgroundColor: Colors.white,
                          foregroundColor: forest,
                          tooltip: '현위치로 이동',
                          onPressed: () async {
                            final loc = await _getCurrentLocation();
                            if (loc != null && mounted) {
                              setState(() => _myLocation = loc);
                              _mapController.move(loc, 14);
                            }
                          },
                          child: const Icon(Icons.my_location),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (!_loading && _results.isEmpty)
                const Text('검색된 시설이 없습니다. 검색어 또는 서버 API 연결을 확인해 주세요.'),
              if (_picked != null)
                Card(
                  color: const Color(0x55d5f347),
                  elevation: 0,
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.place, color: forest),
                    title: Text(
                      _picked!['name'],
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(_picked!['address']),
                  ),
                ),
              const SizedBox(height: 6),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: forest,
                  foregroundColor: Colors.white,
                ),
                onPressed: widget.preview
                    ? () => Navigator.pop(context)
                    : _picked == null
                        ? null
                        : () => Navigator.pop(context, _picked),
                child: Text(widget.preview ? '닫기' : '선택한 배드민턴장으로 결정'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

