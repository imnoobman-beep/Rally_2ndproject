import 'group_client.dart';

enum CompetitionKind {
  exchange('교류전'),
  league('리그');

  const CompetitionKind(this.label);
  final String label;
}

enum CompetitionState {
  forming('참가 동호회 모집 중'),
  ready('대진 확정'),
  completed('종료'),
  cancelled('취소');

  const CompetitionState(this.label);
  final String label;
}

enum CompetitionInvitation {
  invited('응답 대기'),
  accepted('참가 확정'),
  declined('거절');

  const CompetitionInvitation(this.label);
  final String label;
}

class CompetitionHeader {
  CompetitionHeader.fromJson(Object? value) : this._(GroupClient.object(value));
  CompetitionHeader._(Map<String, dynamic> data)
    : id = data['id'] as int,
      hostClubId = data['hostClubId'] as int,
      title = data['title'] as String,
      hostName = data['hostName'] as String,
      venue = data['venue'] as String,
      startsAt = DateTime.parse(data['startsAt'] as String).toLocal(),
      kind = CompetitionKind.values.firstWhere(
        (kind) => kind.name.toUpperCase() == data['kind'],
      ),
      state = CompetitionState.values.firstWhere(
        (state) => state.name.toUpperCase() == data['state'],
      );

  final int id, hostClubId;
  final String title, hostName, venue;
  final DateTime startsAt;
  final CompetitionKind kind;
  final CompetitionState state;
}

class CompetitionClub {
  CompetitionClub.fromJson(Object? value) : this._(GroupClient.object(value));
  CompetitionClub._(Map<String, dynamic> data)
    : id = data['clubId'] as int,
      name = data['name'] as String,
      managed = data['managed'] == true,
      status = CompetitionInvitation.values.firstWhere(
        (item) => item.name.toUpperCase() == data['status'],
      );

  final int id;
  final String name;
  final bool managed;
  final CompetitionInvitation status;
}

class CompetitionFixture {
  CompetitionFixture.fromJson(Object? value)
    : this._(GroupClient.object(value));
  CompetitionFixture._(Map<String, dynamic> data)
    : id = data['id'] as int,
      firstClubId = data['firstClubId'] as int,
      secondClubId = data['secondClubId'] as int,
      round = data['round'] as int,
      firstScore = data['firstScore'] as int?,
      secondScore = data['secondScore'] as int?;

  final int id, firstClubId, secondClubId, round;
  final int? firstScore, secondScore;
}

class CompetitionStanding {
  CompetitionStanding.fromJson(Object? value)
    : this._(GroupClient.object(value));
  CompetitionStanding._(Map<String, dynamic> data)
    : name = data['name'] as String,
      wins = data['wins'] as int,
      losses = data['losses'] as int,
      difference = data['difference'] as int;

  final String name;
  final int wins, losses, difference;
}

class CompetitionDetail {
  CompetitionDetail.fromJson(Object? value) : this._(GroupClient.object(value));
  CompetitionDetail._(Map<String, dynamic> data)
    : competition = CompetitionHeader.fromJson(data['competition']),
      manager = data['manager'] == true,
      clubs = GroupClient.listOf(data['clubs'], CompetitionClub.fromJson),
      fixtures = GroupClient.listOf(
        data['fixtures'],
        CompetitionFixture.fromJson,
      ),
      standings = GroupClient.listOf(
        data['standings'],
        CompetitionStanding.fromJson,
      );

  final CompetitionHeader competition;
  final bool manager;
  final List<CompetitionClub> clubs;
  final List<CompetitionFixture> fixtures;
  final List<CompetitionStanding> standings;
}

class GroupCompetitionApi {
  const GroupCompetitionApi(this.transport);
  final GroupClient transport;
  static const _resource = 'competitions';

  Future<List<CompetitionHeader>> list() => transport.request('GET', [
    _resource,
  ], (value) => GroupClient.listOf(value, CompetitionHeader.fromJson));

  Future<CompetitionDetail> create(
    int club,
    CompetitionKind kind,
    String title,
    DateTime date,
    String venue,
  ) => transport.request(
    'POST',
    [_resource],
    CompetitionDetail.fromJson,
    body: {
      'hostClubId': club,
      'kind': kind.name.toUpperCase(),
      'title': title,
      'startsAt': date.toUtc().toIso8601String(),
      'venue': venue,
    },
  );

  Future<CompetitionDetail> detail(int id) => _request('GET', id, []);
  Future<CompetitionDetail> invite(int id, int club) =>
      _request('POST', id, ['clubs', '$club']);
  Future<CompetitionDetail> withdraw(int id, int club) =>
      _request('DELETE', id, ['clubs', '$club']);
  Future<CompetitionDetail> respond(
    int id,
    int club,
    CompetitionInvitation value,
  ) => _request(
    'PUT',
    id,
    ['clubs', '$club'],
    {'status': value.name.toUpperCase()},
  );
  Future<CompetitionDetail> buildFixtures(int id) =>
      _request('POST', id, ['fixtures']);
  Future<CompetitionDetail> score(int id, int fixture, int first, int second) =>
      _request(
        'PUT',
        id,
        ['fixtures', '$fixture'],
        {'firstScore': first, 'secondScore': second},
      );
  Future<CompetitionDetail> cancel(int id) => _request('PUT', id, ['cancel']);

  Future<CompetitionDetail> _request(
    String method,
    int id,
    List<String> path, [
    Map<String, Object?>? body,
  ]) => transport.request(
    method,
    [_resource, '$id', ...path],
    CompetitionDetail.fromJson,
    body: body,
  );
}
