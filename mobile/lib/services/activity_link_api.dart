import 'club_api.dart';
import 'club_community_api.dart';
import 'group_client.dart';
import 'group_venue.dart';
import 'recruitment_api.dart';
import 'result_source.dart';

enum ActivityTarget {
  event('EVENT'),
  recruitment('RECRUITMENT'),
  match('MATCH');

  const ActivityTarget(this.code);
  final String code;
}

/// 참가가 확정된 회원. [key]는 이 활동 안에서만 쓰는 값이며 로그인 아이디가 아닙니다.
class ActivityPerson {
  ActivityPerson.fromJson(Object? value) : this._(GroupClient.object(value));
  ActivityPerson._(Map<String, dynamic> data)
    : key = data['key'] as String,
      name = data['name'] as String,
      level = data['level'] as String?,
      me = data['me'] == true,
      nearby = data['nearby'] == true;

  final String key, name;
  final String? level;
  final bool me;

  /// 활동 시간에 블루투스로 가까이 있던 기록. 후보를 고를 때 참고만 합니다.
  final bool nearby;
}

class LinkedMatch {
  LinkedMatch.fromJson(Object? value) : this._(GroupClient.object(value));
  LinkedMatch._(Map<String, dynamic> data)
    : match = GroupClient.object(data['match']),
      players = List<String>.from(data['players'] as List),
      host = data['host'] == true,
      player = data['player'] == true,
      createdHere = data['createdHere'] == true,
      otherDay = data['otherDay'] == true;

  /// 경기 탭의 목록과 같은 형식입니다.
  final Map<String, dynamic> match;
  final List<String> players;
  final bool host, player, createdHere, otherDay;

  int get id => match['id'] as int;
}

class LinkedAnalysis {
  LinkedAnalysis.fromJson(Object? value) : this._(GroupClient.object(value));
  LinkedAnalysis._(Map<String, dynamic> data)
    : id = data['id'] as int,
      title = data['title'] as String? ?? '영상 분석',
      status = data['status'] as String? ?? '',
      uploader = data['uploader'] as String? ?? '',
      subject = data['subject'] as String? ?? '',
      activity = data['activity'] as String? ?? '',
      videoId = data['videoId'] as String?,
      mine = data['mine'] == true,
      aboutMe = data['aboutMe'] == true,
      shared = data['shared'] == true,
      subjectAgreed = data['subjectAgreed'] == true,
      canOpen = data['canOpen'] == true;

  final int id;
  final String title, status, uploader, subject, activity;

  /// 영상을 올린 본인에게만 옵니다.
  final String? videoId;
  final bool mine, aboutMe, shared, subjectAgreed, canOpen;

  bool get running => status == 'PENDING' || status == 'PROCESSING';
  String get statusLabel => switch (status) {
    'PENDING' => '분석 대기',
    'PROCESSING' => '분석 중',
    'COMPLETED' => '분석 완료',
    'FAILED' => '분석 실패',
    _ => status,
  };
}

class PlaceReview {
  PlaceReview.fromJson(Object? value) : this._(GroupClient.object(value));
  PlaceReview._(Map<String, dynamic> data)
    : id = data['id'] as int?,
      fromEvent = data['source'] == 'EVENT',
      author = data['author'] as String? ?? '',
      content = data['content'] as String? ?? '',
      createdAt = DateTime.tryParse(data['createdAt'] as String? ?? '')
          ?.toLocal(),
      rating = data['rating'] as int,
      mine = data['mine'] == true;

  final int? id;
  final bool fromEvent, mine;
  final String author, content;
  final DateTime? createdAt;
  final int rating;
}

class ActivityLinks {
  ActivityLinks.fromJson(Object? value) : this._(GroupClient.object(value));
  ActivityLinks._(Map<String, dynamic> data)
    : target = ActivityTarget.values.firstWhere(
        (item) => item.code == data['target'],
      ),
      id = data['id'] as int,
      participant = data['participant'] == true,
      canAddMatch = data['canAddMatch'] == true,
      people = GroupClient.listOf(data['people'], ActivityPerson.fromJson),
      matches = GroupClient.listOf(data['matches'], LinkedMatch.fromJson),
      analyses = GroupClient.listOf(data['analyses'], LinkedAnalysis.fromJson),
      linkedVideos = {...?(data['linkedVideos'] as List?)?.cast<String>()},
      canReview = (data['review'] as Map?)?['canWrite'] == true,
      reviewReason = (data['review'] as Map?)?['reason'] as String?,
      myReview = switch ((data['review'] as Map?)?['mine']) {
        null => null,
        final Object mine => PlaceReview.fromJson(mine),
      };

  /// 게스트 모집은 연결된 동호회 일정으로 바뀌어 옵니다.
  final ActivityTarget target;
  final int id;
  final bool participant, canAddMatch, canReview;
  final List<ActivityPerson> people;
  final List<LinkedMatch> matches;
  final List<LinkedAnalysis> analyses;

  /// 이미 어느 활동에 연결한 내 영상. 영상은 한 번만 연결합니다.
  final Set<String> linkedVideos;
  final String? reviewReason;
  final PlaceReview? myReview;
}

/// 구장을 찾는 조건. 이름만으로는 같은 구장으로 보지 않습니다.
class PlaceQuery {
  const PlaceQuery({
    required this.name,
    this.address = '',
    this.placeId = '',
    this.latitude,
    this.longitude,
  });

  PlaceQuery.venue(GroupVenue venue)
    : this(
        name: venue.name,
        address: venue.address,
        placeId: venue.placeId,
        latitude: venue.latitude,
        longitude: venue.longitude,
      );

  PlaceQuery.match(dynamic match)
    : this(
        name: '${match['locationName'] ?? ''}',
        address: '${match['locationAddress'] ?? ''}',
        latitude: (match['latitude'] as num?)?.toDouble(),
        longitude: (match['longitude'] as num?)?.toDouble(),
      );

  final String name, address, placeId;
  final double? latitude, longitude;

  bool get _located =>
      latitude != null &&
      longitude != null &&
      (latitude != 0 || longitude != 0);
  bool get searchable =>
      name.trim().isNotEmpty &&
      (address.trim().isNotEmpty || placeId.isNotEmpty || _located);

  Map<String, String> get query => {
    'name': name,
    if (address.isNotEmpty) 'address': address,
    if (placeId.isNotEmpty) 'placeId': placeId,
    if (_located) ...{'latitude': '$latitude', 'longitude': '$longitude'},
  };
}

class PlaceActivity {
  PlaceActivity.fromJson(Object? value) : this._(GroupClient.object(value));
  PlaceActivity._(Map<String, dynamic> data)
    : reviews = GroupClient.listOf(data['reviews'], PlaceReview.fromJson),
      clubs = GroupClient.listOf(data['clubs'], Club.fromJson),
      recruitments = GroupClient.listOf(
        data['recruitments'],
        Recruitment.fromJson,
      );

  final List<PlaceReview> reviews;
  final List<Club> clubs;
  final List<Recruitment> recruitments;

  double get average =>
      reviews.fold(0, (sum, review) => sum + review.rating) / reviews.length;
}

typedef MatchLink = ({int matchId, int? eventId, int? recruitmentId});

MatchLink _matchLink(Object? value) {
  final data = GroupClient.object(value);
  return (
    matchId: data['matchId'] as int,
    eventId: data['eventId'] as int?,
    recruitmentId: data['recruitmentId'] as int?,
  );
}

class ActivityLinkApi {
  const ActivityLinkApi(this.transport);
  final GroupClient transport;

  static List<String> _path(ActivityTarget target, int id) => [
    'activities',
    target.code,
    '$id',
  ];

  Future<void> _done(
    String method,
    List<String> path, [
    Map<String, Object?>? body,
  ]) => transport.request<void>(method, path, (_) {}, body: body);

  Future<ActivityLinks> view(ActivityTarget target, int id) =>
      transport.request('GET', _path(target, id), ActivityLinks.fromJson);

  /// [match]는 경기 등록 화면의 입력이고 [players]는 함께할 참가자의 key입니다.
  Future<ActivityLinks> addMatch(
    ActivityTarget target,
    int id,
    Map<String, dynamic> match,
    List<String> players,
  ) => transport.request(
    'POST',
    [..._path(target, id), 'matches'],
    ActivityLinks.fromJson,
    body: {
      for (final field in const [
        'title',
        'matchDate',
        'matchType',
        'venueType',
        'locationName',
        'locationAddress',
        'latitude',
        'longitude',
      ])
        field: match[field],
      'players': players,
    },
  );

  Future<List<Map<String, dynamic>>> linkableMatches(
    ActivityTarget target,
    int id,
  ) => transport.request('GET', [
    ..._path(target, id),
    'linkable-matches',
  ], (value) => GroupClient.listOf(value, GroupClient.object));

  Future<ActivityLinks> linkMatch(ActivityTarget target, int id, int matchId) =>
      transport.request('PUT', [
        ..._path(target, id),
        'matches',
        '$matchId',
      ], ActivityLinks.fromJson);

  Future<void> unlinkMatch(int matchId) =>
      _done('DELETE', ['matches', '$matchId', 'link']);

  Future<void> leaveMatch(int matchId) =>
      _done('DELETE', ['matches', '$matchId', 'participation']);

  /// [subject]가 null이면 내가 분석 대상입니다.
  Future<ActivityLinks> addAnalysis(
    ActivityTarget target,
    int id,
    String videoId,
    String? subject,
  ) => transport.request(
    'POST',
    [..._path(target, id), 'analyses'],
    ActivityLinks.fromJson,
    body: {'videoId': videoId, 'subject': subject},
  );

  Future<void> shareAnalysis(int linkId, bool shared) =>
      _done('PUT', ['analysis-links', '$linkId', 'sharing'], {'value': shared});

  Future<void> agreeAnalysis(int linkId, bool agreed) => _done(
    'PUT',
    ['analysis-links', '$linkId', 'agreement'],
    {'value': agreed},
  );

  Future<void> removeAnalysis(int linkId) =>
      _done('DELETE', ['analysis-links', '$linkId']);

  Future<ActivityLinks> addReview(int eventId, int rating, String content) =>
      transport.request(
        'POST',
        [..._path(ActivityTarget.event, eventId), 'venue-review'],
        ActivityLinks.fromJson,
        body: {'rating': rating, 'content': content},
      );

  Future<void> deleteReview(int id) =>
      _done('DELETE', ['venue-reviews', '$id']);

  /// 운영진의 휴대전화가 만난 참가자의 출석부 key. 출석을 바꾸지 않습니다.
  Future<Set<String>> nearbyParticipants(int eventId) => transport.request(
    'GET',
    [..._path(ActivityTarget.event, eventId), 'nearby-participants'],
    (value) => Set<String>.from(value as List),
  );

  Future<List<MatchLink>> myMatches() => transport.request('GET', [
    'mine',
    'match-links',
  ], (value) => GroupClient.listOf(value, _matchLink));

  Future<ActivityHistory> history() =>
      transport.request('GET', ['mine', 'history'], ActivityHistory.fromJson);

  Future<PlaceActivity> place(PlaceQuery place) => transport.request(
    'GET',
    ['venues'],
    PlaceActivity.fromJson,
    query: place.query,
  );
}

/// 활동에 공유된 분석 결과. 올린 사람의 영상 번호 대신 연결 번호로 읽습니다.
class LinkedResults implements ResultSource {
  const LinkedResults(this.transport);
  final GroupClient transport;

  @override
  Future<Report> load(String id) async {
    try {
      return checkedReport(
        await transport.request('GET', [
          'analysis-links',
          id,
          'result',
        ], GroupClient.object),
      );
    } on GroupRequestException catch (error) {
      throw ResultIssue(error.message);
    }
  }
}

typedef HistoryClub = ({
  int id,
  String name,
  bool owner,
  bool staff,
  bool closed,
  int events,
  int present,
});
typedef HistoryEvent = ({
  int id,
  int clubId,
  String clubName,
  String title,
  DateTime startsAt,
  bool guest,
  ClubCheckInStatus checkIn,
});
typedef HistoryRecruitment = ({
  int id,
  String title,
  DateTime startsAt,
  RecruitmentType type,
  bool owner,
  List<String> partners,
});

/// 블루투스가 서로의 기록으로 확인한 함께 운동한 회원. [key]는 로그인 아이디가 아닙니다.
class Companion {
  Companion.fromJson(Object? value) : this._(GroupClient.object(value));
  Companion._(Map<String, dynamic> data)
    : key = data['key'] as String? ?? '',
      name = data['name'] as String,
      level = data['level'] as String?,
      days = data['days'] as int? ?? 0,
      total = Duration(milliseconds: data['totalMs'] as int? ?? 0),
      lastAt = (data['lastAtMs'] as int? ?? 0) == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(data['lastAtMs'] as int),
      clubs = List<String>.from(data['clubs'] as List? ?? const []),
      matches = data['matches'] as int? ?? 0,
      wins = data['wins'] as int? ?? 0,
      losses = data['losses'] as int? ?? 0,
      recruitmentId = data['recruitmentId'] as int?;

  final String key, name;
  final String? level;

  /// 함께 운동한 날 수와, 겹친 기록을 한 번만 센 시간.
  final int days;
  final Duration total;
  final DateTime? lastAt;
  final List<String> clubs;

  /// 함께 뛴 끝난 경기. 복식은 팀이 저장되지 않아 승패는 단식만 압니다.
  final int matches, wins, losses;

  /// 이 회원이 모집 중이고 내가 신청할 수 있는 파트너 모집.
  final int? recruitmentId;
}

/// 내 활동 기록. 참가, 출석, 경기, 공동 활동은 서로 다른 기록입니다.
class ActivityHistory {
  ActivityHistory.fromJson(Object? value) : this._(GroupClient.object(value));
  ActivityHistory._(Map<String, dynamic> data)
    : clubs = GroupClient.listOf(data['clubs'], _club),
      events = GroupClient.listOf(data['events'], _event),
      recruitments = GroupClient.listOf(data['recruitments'], _recruitment),
      companions = GroupClient.listOf(data['companions'], Companion.fromJson),
      matches = GroupClient.listOf(data['matches'], _matchLink),
      analyses = GroupClient.listOf(data['analyses'], LinkedAnalysis.fromJson),
      unavailable = {...?(data['unavailable'] as List?)?.cast<String>()};

  final List<HistoryClub> clubs;
  final List<HistoryEvent> events;
  final List<HistoryRecruitment> recruitments;
  final List<Companion> companions;
  final List<MatchLink> matches;
  final List<LinkedAnalysis> analyses;

  /// 서버가 읽지 못한 목록의 이름. 비어 있어도 기록이 없다는 뜻이 아닙니다.
  final Set<String> unavailable;

  static HistoryClub _club(Object? value) {
    final data = GroupClient.object(value);
    return (
      id: data['id'] as int,
      name: data['name'] as String,
      owner: data['owner'] == true,
      staff: data['staff'] == true,
      closed: data['closed'] == true,
      events: data['events'] as int,
      present: data['present'] as int,
    );
  }

  static HistoryEvent _event(Object? value) {
    final data = GroupClient.object(value);
    return (
      id: data['id'] as int,
      clubId: data['clubId'] as int,
      clubName: data['clubName'] as String,
      title: data['title'] as String,
      startsAt: DateTime.parse(data['startsAt'] as String).toLocal(),
      guest: data['guest'] == true,
      checkIn: ClubCheckInStatus.values.firstWhere(
        (item) => item.code == data['checkIn'],
        orElse: () => ClubCheckInStatus.unmarked,
      ),
    );
  }

  static HistoryRecruitment _recruitment(Object? value) {
    final data = GroupClient.object(value);
    return (
      id: data['id'] as int,
      title: data['title'] as String,
      startsAt: DateTime.parse(data['startsAt'] as String).toLocal(),
      type: RecruitmentType.parse(data['type'] as String),
      owner: data['owner'] == true,
      partners: List<String>.from(data['partners'] as List),
    );
  }
}
