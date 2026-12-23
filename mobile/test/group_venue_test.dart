import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/group_nearby_filter.dart';
import 'package:rally_mobile/screens/group_venue_field.dart';
import 'package:rally_mobile/services/club_api.dart';
import 'package:rally_mobile/services/club_community_api.dart';
import 'package:rally_mobile/services/group_client.dart';
import 'package:rally_mobile/services/group_venue.dart';
import 'package:rally_mobile/services/recruitment_api.dart';

const venue = GroupVenue(
  name: '테스트 체육관',
  address: '서울 동작구 테스트로',
  latitude: 37.5,
  longitude: 126.95,
  placeId: '42',
  venueType: '체육관',
);

void main() {
  test('선택한 장소의 좌표와 ID를 보존하고, 잘못된 좌표는 거부한다', () {
    final parsed = GroupVenue.parse(venue.toJson())!;
    expect(parsed.placeId, '42');
    expect(parsed.region, '서울 동작구');
    expect(parsed.distanceKm(const LatLng(37.5, 126.95)), closeTo(0, 0.001));
    expect(GroupVenue.parse({...venue.toJson(), 'latitude': 100}), isNull);
    expect(GroupVenue.parse({...venue.toJson(), 'longitude': 'NaN'}), isNull);
    expect(GroupVenue.parse(null), isNull);
    const nearby = NearbyVenueFilter(LatLng(37.5, 126.95), 1);
    expect(nearby.includes(venue), isTrue);
    expect(nearby.includes(null), isFalse);
    expect(
      nearby.includes(
        const GroupVenue(
          name: '다른 구장',
          address: '서울',
          latitude: 37.52,
          longitude: 126.95,
        ),
      ),
      isFalse,
    );
  });

  test('기존 경기 API를 재사용하고 빈 검색과 장애를 구분한다', () async {
    var fail = false;
    final api = GroupVenueSearch(
      baseUrl: 'http://localhost/rally-mvc/api/',
      client: MockClient((request) async {
        expect(request.url.path, '/rally-mvc/api/matches/places');
        expect(request.url.queryParameters['query'], '동작구');
        expect(request.url.queryParameters['strict'], 'true');
        return http.Response('[]', fail ? 503 : 200);
      }),
    );
    expect(await api.search('동작구', '전체'), isEmpty);
    fail = true;
    await expectLater(
      api.search('동작구', '전체'),
      throwsA(isA<GroupRequestException>()),
    );
  });

  test('레거시 동호회·일정·모집 응답과 선택 장소를 함께 읽는다', () {
    final club = {
      'id': 1,
      'name': '동호회',
      'region': '서울',
      'venue': venue.name,
      'schedule': '토요일',
      'description': '',
    };
    final event = {
      'id': 1,
      'title': '정기모임',
      'startsAt': '2099-01-01T12:00:00Z',
      'venue': venue.name,
      'attendees': 0,
      'attending': false,
    };
    final recruitment = {
      'id': 1,
      'type': 'PARTNER',
      'title': '파트너',
      'startsAt': '2099-01-01T12:00:00Z',
      'location': venue.name,
      'capacity': 2,
      'description': '',
    };
    expect(Club.fromJson(club).venueInfo, isNull);
    expect(ClubEvent.fromJson(event).venueInfo, isNull);
    expect(Recruitment.fromJson(recruitment).venueInfo, isNull);
    expect(
      Club.fromJson({...club, 'venueInfo': venue.toJson()}).venueInfo?.placeId,
      '42',
    );
    expect(
      ClubEvent.fromJson({...event, 'venueInfo': venue.toJson()})
          .venueInfo
          ?.placeId,
      '42',
    );
    expect(
      Recruitment.fromJson({...recruitment, 'venueInfo': venue.toJson()})
          .venueInfo
          ?.placeId,
      '42',
    );
  });

  test('모집 등록 시 장소의 스냅샷을 전달한다', () async {
    final api = RecruitmentApi(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map;
        expect(body['location'], venue.name);
        expect(body['venueInfo'], venue.toJson());
        return http.Response(
          jsonEncode({...body, 'id': 1}),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final saved = await api.create(
      title: '파트너',
      type: RecruitmentType.partner,
      startsAt: DateTime.utc(2099),
      location: venue.name,
      capacity: 2,
      description: '',
      venueInfo: venue,
    );
    expect(saved.venueInfo?.placeId, '42');
  });

  testWidgets('장소 직접 수정 시 이전 좌표를 해제한다', (tester) async {
    final controller = TextEditingController(text: venue.name);
    GroupVenue? selected = venue;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupVenueField(
            controller: controller,
            label: '장소',
            value: venue,
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '직접 입력 구장');
    expect(selected, isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
