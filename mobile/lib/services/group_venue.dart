import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'api_endpoint.dart';
import 'group_client.dart';

/// The chosen venue is a snapshot, not a live reference to a match.
class GroupVenue {
  const GroupVenue({
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.placeId = '',
    this.venueType = '',
  });

  final String name, address, placeId, venueType;
  final double latitude, longitude;

  static GroupVenue? parse(Object? data) {
    if (data is! Map) return null;
    final name = data['name'];
    final address = data['address'];
    final lat = double.tryParse('${data['latitude'] ?? data['lat']}');
    final lng = double.tryParse('${data['longitude'] ?? data['lng']}');
    if (name is! String ||
        name.trim().isEmpty ||
        address is! String ||
        address.trim().isEmpty ||
        lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        (lat == 0 && lng == 0)) {
      return null;
    }
    return GroupVenue(
      name: name,
      address: address,
      latitude: lat,
      longitude: lng,
      placeId: (data['placeId'] ?? '').toString(),
      venueType: (data['venueType'] ?? '').toString(),
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'placeId': placeId,
    'venueType': venueType,
  };

  String get region {
    final parts = address.trim().split(RegExp(r'\s+'));
    return parts.take(2).join(' ');
  }

  LatLng get point => LatLng(latitude, longitude);
  double distanceKm(LatLng origin) =>
      const Distance(roundResult: false).as(LengthUnit.Meter, origin, point) /
      1000;
}

class GroupVenueSearch {
  const GroupVenueSearch({this.client, this.baseUrl});
  final http.Client? client;
  final String? baseUrl;

  Future<List<dynamic>> search(String query, String type) async {
    final base = Uri.parse(baseUrl ?? rallyApi);
    final uri = base.replace(
      pathSegments: [
        ...base.pathSegments.where((v) => v.isNotEmpty),
        'matches',
        'places',
      ],
      queryParameters: {
        'query': query.trim(),
        'venueType': type,
        'strict': 'true',
      },
    );
    final response = await (client?.get(uri) ?? http.get(uri)).timeout(
      const Duration(seconds: 12),
    );
    if (response.statusCode != 200) {
      throw const GroupRequestException(
        '장소 검색에 연결할 수 없습니다. 직접 입력하거나 다시 시도해 주세요.',
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) throw const FormatException('Invalid place response');
    return data.whereType<Map>().toList();
  }
}
