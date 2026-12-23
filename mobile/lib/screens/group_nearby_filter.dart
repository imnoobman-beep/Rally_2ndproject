import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/group_venue.dart';

class NearbyVenueFilter {
  const NearbyVenueFilter(this.origin, this.radiusKm);
  final LatLng origin;
  final int radiusKm;

  bool includes(GroupVenue? venue) =>
      venue != null && venue.distanceKm(origin) <= radiusKm;
}

/// Location is only requested on explicit user action, never saved or sent.
class NearbyVenueControl extends StatefulWidget {
  const NearbyVenueControl({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final NearbyVenueFilter? value;
  final ValueChanged<NearbyVenueFilter?> onChanged;

  @override
  State<NearbyVenueControl> createState() => _NearbyVenueControlState();
}

class _NearbyVenueControlState extends State<NearbyVenueControl> {
  bool _busy = false;
  String? _error;

  Future<void> _activate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('위치 서비스가 꺼져 있습니다.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('위치 권한을 허용해 주세요.');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (mounted) {
        widget.onChanged(
          NearbyVenueFilter(LatLng(position.latitude, position.longitude), 5),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is StateError
              ? error.message.toString()
              : '현재 위치를 확인하지 못했습니다. 장소명 검색을 이용해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            FilterChip(
              avatar: const Icon(Icons.my_location, size: 18),
              label: Text(_busy ? '위치 확인 중' : '내 주변'),
              selected: filter != null,
              onSelected: _busy
                  ? null
                  : (selected) {
                      if (selected) {
                        _activate();
                      } else {
                        widget.onChanged(null);
                      }
                    },
            ),
            if (filter != null)
              DropdownButton<int>(
                value: filter.radiusKm,
                items: [
                  for (final radius in [1, 3, 5, 10, 20])
                    DropdownMenuItem(
                      value: radius,
                      child: Text('$radius km 이내'),
                    ),
                ],
                onChanged: (radius) {
                  if (radius != null) {
                    widget.onChanged(NearbyVenueFilter(filter.origin, radius));
                  }
                },
              ),
          ],
        ),
        if (filter != null) const Text('직선거리 가까운 순 · 위치가 등록된 장소만 표시'),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
