import 'activity_link_api.dart';
import 'group_client.dart';

/// 어느 날 또는 어느 일정에서 가까이 있던 회원.
class JointPerson {
  JointPerson.fromJson(Object? value) : this._(GroupClient.object(value));
  JointPerson._(Map<String, dynamic> data)
    : key = data['key'] as String,
      name = data['name'] as String,
      level = data['level'] as String?,
      total = Duration(milliseconds: data['totalMs'] as int),
      startedAt = DateTime.fromMillisecondsSinceEpoch(
        data['startedAtMs'] as int,
      ),
      endedAt = DateTime.fromMillisecondsSinceEpoch(data['endedAtMs'] as int),
      first = data['first'] == true,
      participant = data['participant'] == true;

  final String key, name;
  final String? level;
  final Duration total;
  final DateTime startedAt, endedAt;

  /// 이날 처음 함께 운동했습니다.
  final bool first;

  /// 일정의 기록에서만 옵니다. 그 일정의 참가 확정자입니다.
  final bool participant;
}

class JointEvent {
  JointEvent.fromJson(Object? value) : this._(GroupClient.object(value));
  JointEvent._(Map<String, dynamic> data)
    : id = data['id'] as int,
      clubId = data['clubId'] as int,
      clubName = data['clubName'] as String? ?? '',
      title = data['title'] as String,
      attending = data['attending'] == true;

  final int id, clubId;
  final String clubName, title;
  final bool attending;
}

/// 가까이 있던 회원과 내가 같은 시간대에 뛴 경기. 연결 전에는 추정입니다.
class JointMatch {
  JointMatch.fromJson(Object? value) : this._(GroupClient.object(value));
  JointMatch._(Map<String, dynamic> data)
    : id = data['id'] as int,
      title = data['title'] as String? ?? '경기',
      matchDate = data['matchDate'] as String? ?? '',
      matchType = data['matchType'] as String? ?? '',
      linked = data['linked'] == true,
      finished = data['finished'] == true,
      nearbyPlayers = List<String>.from(
        data['nearbyPlayers'] as List? ?? const [],
      );

  final int id;
  final String title, matchDate, matchType;
  final bool linked, finished;

  /// 날짜를 뺀 경기 시간.
  String get time => matchDate.split(' ').skip(1).join(' ');

  /// 경기 참가자 가운데 가까이 있던 회원. 영상 속 인물을 뜻하지 않습니다.
  final List<String> nearbyPlayers;
}

/// 아직 활동에 연결하지 않은 내 영상. 촬영 시각이 아니라 올린 시각만 압니다.
class JointVideo {
  JointVideo.fromJson(Object? value) : this._(GroupClient.object(value));
  JointVideo._(Map<String, dynamic> data)
    : id = data['videoId'] as String,
      title = data['title'] as String? ?? '영상 분석',
      uploadedAt = DateTime.parse(data['uploadedAt'] as String).toLocal();

  final String id, title;
  final DateTime uploadedAt;
}

/// 하루 동안의 공동 운동. 동호회별로 켜던 때의 기록에만 동호회가 있습니다.
class JointSession {
  JointSession.fromJson(Object? value) : this._(GroupClient.object(value));
  JointSession._(Map<String, dynamic> data)
    : clubName = data['clubName'] as String?,
      startedAt = DateTime.fromMillisecondsSinceEpoch(
        data['startedAtMs'] as int,
      ),
      endedAt = DateTime.fromMillisecondsSinceEpoch(data['endedAtMs'] as int),
      total = Duration(milliseconds: data['totalMs'] as int),
      people = GroupClient.listOf(data['people'], JointPerson.fromJson),
      events = GroupClient.listOf(data['events'], JointEvent.fromJson),
      matches = GroupClient.listOf(data['matches'], JointMatch.fromJson),
      analyses = GroupClient.listOf(data['analyses'], LinkedAnalysis.fromJson),
      videos = GroupClient.listOf(data['videos'], JointVideo.fromJson);

  final String? clubName;
  final DateTime startedAt, endedAt;

  /// 여러 명과 겹친 시간도 한 번만 셉니다.
  final Duration total;
  final List<JointPerson> people;
  final List<JointEvent> events;
  final List<JointMatch> matches;
  final List<LinkedAnalysis> analyses;
  final List<JointVideo> videos;
}

class JointActivity {
  JointActivity.fromJson(Object? value) : this._(GroupClient.object(value));
  JointActivity._(Map<String, dynamic> data)
    : companions = GroupClient.listOf(data['companions'], Companion.fromJson),
      sessions = GroupClient.listOf(data['sessions'], JointSession.fromJson),
      days = data['days'] as int,
      count = data['count'] as int,
      matches = data['matches'] as int,
      total = Duration(milliseconds: data['totalMs'] as int),
      incomplete = (data['unavailable'] as List? ?? const []).isNotEmpty;

  final List<Companion> companions;

  /// 최근 기록부터 최대 100회. 아래 합계는 여기에 없는 기록까지 모두 셉니다.
  final List<JointSession> sessions;

  /// 공동 운동일(날짜)과 운동 횟수(날짜마다 1회, 이전 기록은 동호회마다 1회), 함께한 회원과 같은 시간에 뛴 경기 수.
  final int days, count, matches;

  /// 여러 회원이나 겹친 기록도 한 번만 센 시간.
  final Duration total;

  /// 일부를 읽지 못했습니다. 비어 있어도 기록이 없다는 뜻이 아닙니다.
  final bool incomplete;
}

class JointActivityApi {
  const JointActivityApi(this.transport);
  final GroupClient transport;

  /// [clubId]가 있으면 그 동호회의 현재 회원과 함께한 기록만 봅니다.
  Future<JointActivity> view({int? clubId}) => transport.request(
    'GET',
    ['mine', 'joint-activity'],
    JointActivity.fromJson,
    query: {if (clubId != null) 'clubId': '$clubId'},
  );

  /// 일정 시간에 내 휴대전화가 확인한 회원. 출석을 바꾸지 않습니다.
  Future<List<JointPerson>> event(int eventId) => transport.request('GET', [
    'activities',
    ActivityTarget.event.code,
    '$eventId',
    'joint-records',
  ], (value) => GroupClient.listOf(value, JointPerson.fromJson));
}
