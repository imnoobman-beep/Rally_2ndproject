import 'club_community_api.dart';
import 'group_client.dart';
import 'group_venue.dart';
import 'recruitment_api.dart';

const clubWeekdays = ['월', '화', '수', '목', '금', '토', '일'];
const clubPeriods = {
  '': '전체',
  'MORNING': '오전',
  'AFTERNOON': '오후',
  'EVENING': '저녁',
};

class Club {
  const Club(
    this.id,
    this.name,
    this.region,
    this.venue,
    this.schedule,
    this.description, {
    this.weekdayMask = 0,
    this.activityPeriod = '',
    this.monthlyFee,
    this.joinTerms = '',
    this.memberCount = 1,
    this.recruiting = false,
    this.membership = ClubMembership.none,
    this.nextEventAt,
    this.venueInfo,
    this.closed = false,
  });

  factory Club.fromJson(Object? data) {
    if (data case {
      'id': final int id,
      'name': final String name,
      'region': final String region,
      'venue': final String venue,
      'schedule': final String schedule,
      'description': final String description,
    }) {
      final fields = data as Map;
      return Club(
        id,
        name,
        region,
        venue,
        schedule,
        description,
        weekdayMask: fields['weekdayMask'] as int? ?? 0,
        activityPeriod: fields['activityPeriod'] as String? ?? '',
        monthlyFee: fields['monthlyFee'] as int?,
        joinTerms: fields['joinTerms'] as String? ?? '',
        memberCount: fields['memberCount'] as int? ?? 1,
        recruiting: fields['recruiting'] == true,
        closed: fields['closed'] == true,
        membership: ClubMembership.parse(
          fields['membership'] as String? ?? 'NONE',
        ),
        venueInfo: GroupVenue.parse(fields['venueInfo']),
        nextEventAt: DateTime.tryParse(fields['nextEventAt'] as String? ?? '')
            ?.toLocal(),
      );
    }
    throw const FormatException('Invalid club');
  }

  final int id, weekdayMask, memberCount;
  final String name,
      region,
      venue,
      schedule,
      description,
      activityPeriod,
      joinTerms;
  final int? monthlyFee;
  final bool recruiting, closed;
  final ClubMembership membership;
  final DateTime? nextEventAt;
  final GroupVenue? venueInfo;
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

  Future<List<Club>> search({
    String name = '',
    String region = '',
    int day = 0,
    String period = '',
    int? maxFee,
    bool recruiting = false,
    String sort = '',
  }) => transport.request(
    'GET',
    [_resource],
    (data) => GroupClient.listOf(data, Club.fromJson),
    query: {
      'name': name,
      'region': region,
      'day': '$day',
      'period': period,
      if (maxFee != null) 'maxFee': '$maxFee',
      'recruiting': '$recruiting',
      'sort': sort,
    },
  );

  Future<ClubDetail> detail(int id) =>
      transport.request('GET', [_resource, '$id'], ClubDetail.fromJson);

  Future<List<Club>> mine({bool applications = false}) => transport.request(
    'GET',
    [_resource, 'mine', if (applications) 'applications'],
    (data) => GroupClient.listOf(data, Club.fromJson),
  );

  Future<List<MyClubEvent>> myEvents() => transport.request('GET', [
    _resource,
    'mine',
    'events',
  ], (data) => GroupClient.listOf(data, MyClubEvent.fromJson));

  Future<Club> save(Map<String, Object?> values, {int? id}) =>
      transport.request(
        id == null ? 'POST' : 'PUT',
        [_resource, if (id != null) '$id'],
        Club.fromJson,
        body: values,
        expectedStatus: id == null ? 201 : 200,
      );
}
