import 'group_client.dart';
import 'recruitment_api.dart';

class Club {
  const Club(
    this.id,
    this.name,
    this.region,
    this.venue,
    this.schedule,
    this.description,
  );

  factory Club.fromJson(Object? data) {
    if (data case {
      'id': final int id,
      'name': final String name,
      'region': final String region,
      'venue': final String venue,
      'schedule': final String schedule,
      'description': final String description,
    }) {
      return Club(id, name, region, venue, schedule, description);
    }
    throw const FormatException('Invalid club');
  }

  final int id;
  final String name;
  final String region;
  final String venue;
  final String schedule;
  final String description;
}

class ClubDetail {
  const ClubDetail(this.club, this.manager, this.recruitments);
  factory ClubDetail.fromJson(Object? data) {
    if (data case {
      'club': final club,
      'manager': final bool manager,
      'recruitments': final posts,
    }) {
      return ClubDetail(
        Club.fromJson(club),
        manager,
        GroupClient.listOf(posts, Recruitment.fromJson),
      );
    }
    throw const FormatException('Invalid club detail');
  }

  final Club club;
  final bool manager;
  final List<Recruitment> recruitments;
}

class ClubApi {
  const ClubApi(this.transport);

  final GroupClient transport;
  static const _resource = 'clubs';

  Future<List<Club>> search({String name = '', String region = ''}) =>
      transport.request(
        'GET',
        [_resource],
        (data) => GroupClient.listOf(data, Club.fromJson),
        query: {'name': name, 'region': region},
      );

  Future<ClubDetail> detail(int id) =>
      transport.request('GET', [_resource, '$id'], ClubDetail.fromJson);
  Future<List<Club>> mine() => transport.request('GET', [
    _resource,
    'mine',
  ], (data) => GroupClient.listOf(data, Club.fromJson));

  Future<Club> create(Map<String, Object?> values) => transport.request(
    'POST',
    [_resource],
    Club.fromJson,
    body: values,
    expectedStatus: 201,
  );
}
