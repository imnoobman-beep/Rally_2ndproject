import '../theme/app_text.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import 'club_directory_card.dart';

/// Group clubs sharing a court instead of hiding them behind overlapping pins.
Map<LatLng, List<Club>> clubMapPins(Iterable<Club> clubs) {
  final pins = <LatLng, List<Club>>{};
  for (final club in clubs) {
    if (club.venueInfo case final venue?) {
      (pins[venue.point] ??= []).add(club);
    }
  }
  return pins;
}

class ClubDirectoryMap extends StatefulWidget {
  const ClubDirectoryMap({
    super.key,
    required this.clubs,
    required this.onOpen,
    this.origin,
    this.tileProvider,
  });
  final List<Club> clubs;
  final ValueChanged<Club> onOpen;
  final LatLng? origin;
  final TileProvider? tileProvider;

  @override
  State<ClubDirectoryMap> createState() => _ClubDirectoryMapState();
}

class _ClubDirectoryMapState extends State<ClubDirectoryMap> {
  LatLng? _selected;

  @override
  Widget build(BuildContext context) {
    final pins = clubMapPins(widget.clubs);
    final points = pins.keys.toList();
    final missing = widget.clubs.where((club) => club.venueInfo == null).length;
    final selected = pins.containsKey(_selected) ? _selected : null;
    final visible = selected == null ? widget.clubs : pins[selected]!;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('동호회 지도')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                '동호회 ${widget.clubs.length}개 · 장소 등록 ${widget.clubs.length - missing}개'
                '${missing == 0 ? '' : ' · 지도 미등록 $missing개'}',
              ),
            ),
            Expanded(
              flex: 5,
              child: points.isEmpty
                  ? const Center(child: Text('좌표가 등록된 동호회가 없습니다.'))
                  : Stack(
                      children: [
                        FlutterMap(
                          options: MapOptions(
                            initialCenter: points.first,
                            initialZoom: 14,
                            initialCameraFit: points.length > 1
                                ? CameraFit.coordinates(
                                    coordinates: points,
                                    padding: const EdgeInsets.all(40),
                                    maxZoom: 14,
                                  )
                                : null,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.rally.app',
                              tileProvider: widget.tileProvider,
                            ),
                            MarkerLayer(
                              markers: [
                                for (final entry in pins.entries)
                                  Marker(
                                    point: entry.key,
                                    width: 48,
                                    height: 48,
                                    child: Semantics(
                                      button: true,
                                      label:
                                          '${entry.value.first.venue} 동호회 ${entry.value.length}개',
                                      child: GestureDetector(
                                        onTap: () => setState(
                                          () => _selected = entry.key,
                                        ),
                                        child: Container(
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: selected == entry.key
                                                ? colors.tertiary
                                                : colors.primary,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: Text(
                                            '${entry.value.length}',
                                            style: const TextStyle(
                                              fontFamily: AppText.family,
                                              fontSize: AppText.subtitleSize,
                                              fontWeight:
                                                  AppText.subtitleWeight,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const Positioned(
                          bottom: 2,
                          right: 4,
                          child: ColoredBox(
                            color: Colors.white,
                            child: Text(
                              '© OpenStreetMap contributors',
                              style: TextStyle(
                                fontFamily: AppText.family,
                                fontSize: AppText.detailSize,
                                fontWeight: AppText.detailWeight,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selected == null
                          ? '전체 검색 결과'
                          : '선택 장소 · ${visible.length}개',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (selected != null)
                    TextButton(
                      onPressed: () => setState(() => _selected = null),
                      child: const Text('전체 보기'),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final club = visible[index];
                  return DiscoveryClubCard(
                    club: club,
                    distanceKm: widget.origin == null
                        ? null
                        : club.venueInfo?.distanceKm(widget.origin!),
                    onOpen: () => widget.onOpen(club),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
