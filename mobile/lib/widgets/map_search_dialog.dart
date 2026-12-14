import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/match_api.dart';

class MapSearchDialog extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;

  const MapSearchDialog({
    super.key,
    this.forestColor = const Color(0xff123e2c),
    this.limeColor = const Color(0xffd5f347),
  });

  @override
  State<MapSearchDialog> createState() => _MapSearchDialogState();
}

class _MapSearchDialogState extends State<MapSearchDialog> {
  final MapController _mapController = MapController();
  final TextEditingController _queryCtrl = TextEditingController();

  bool _badmintonOnly = true;
  bool _loading = false;
  LatLng? _myLocation;
  List<dynamic> _results = [];
  Map<String, dynamic>? _picked;

  @override
  void initState() {
    super.initState();
    _runSearch(moveMap: false);
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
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
      return null;
    }
  }

  Future<void> _runSearch({bool moveMap = true}) async {
    setState(() => _loading = true);
    final raw = _queryCtrl.text.trim();

    String keyword;
    if (raw.isEmpty) {
      keyword = '배드민턴';
    } else if (_badmintonOnly && !raw.contains('배드민턴')) {
      keyword = '$raw 배드민턴';
    } else {
      keyword = raw;
    }

    List<dynamic> fetched = [];
    if (raw.isEmpty) {
      final queries = [
        '서울 배드민턴',
        '경기 배드민턴',
        '인천 배드민턴',
        '대전 배드민턴',
        '대구 배드민턴',
        '부산 배드민턴',
        '광주 배드민턴',
      ];
      final responses = await Future.wait(
        queries.map((q) => MatchApi.searchPlaces(q)),
      );
      final seen = <String>{};
      for (final list in responses) {
        for (final item in list) {
          final id = (item['id'] ?? item['place_name'] ?? '').toString();
          if (seen.add(id)) fetched.add(item);
        }
      }
    } else {
      fetched = await MatchApi.searchPlaces(keyword);
    }
    final filtered = _badmintonOnly ? _filterBadmintonOnly(fetched) : fetched;

    if (!mounted) return;
    setState(() {
      _results = filtered;
      _loading = false;
    });

    if (moveMap && filtered.isNotEmpty) {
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
                  Text(
                    '전국 배드민턴장 지도 검색',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: forest,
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
                                final name = p['place_name'] ?? '';
                                final addr =
                                    (p['road_address_name'] != null &&
                                        p['road_address_name']
                                            .toString()
                                            .isNotEmpty)
                                    ? p['road_address_name']
                                    : (p['address_name'] ?? '');
                                final isSelected = _picked?['name'] == name;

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
                onPressed: _picked == null
                    ? null
                    : () => Navigator.pop(context, _picked),
                child: const Text('선택한 배드민턴장으로 결정'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
