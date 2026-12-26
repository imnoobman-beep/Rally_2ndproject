import '../group_client.dart';
import 'club_ble_token.dart';
import 'club_proximity_outbox.dart';
import 'proximity_session.dart';

class ClubProximityLease {
  final String token;
  final int issuedAtMs, expiresAtMs;

  const ClubProximityLease(this.token, this.issuedAtMs, this.expiresAtMs);

  factory ClubProximityLease.fromJson(Object? value) {
    final data = GroupClient.object(value);
    final token = data['token'] as String;
    final start = data['issuedAtMs'] as int;
    final end = data['expiresAtMs'] as int;
    if (!ClubBleToken.isValid(token) || start <= 0 || end <= start) {
      throw const FormatException('잘못된 참여 토큰');
    }
    return ClubProximityLease(token, start, end);
  }
}

/// 서버가 함께 운동하기를 켠 회원임을 확인한 상대. [key]는 활동 이력의 peerKey와 같고 로그인 아이디가 아니다.
class ClubPeer {
  final String key, name;
  final String? level;

  /// 이번 활동 전까지 함께 운동한 기록.
  final int days;
  final Duration total;
  final DateTime? lastAt;

  const ClubPeer(
    this.key,
    this.name, {
    this.level,
    this.days = 0,
    this.total = Duration.zero,
    this.lastAt,
  });

  factory ClubPeer.fromJson(Object? value) {
    final data = GroupClient.object(value);
    final last = data['lastAtMs'] as int? ?? 0;
    return ClubPeer(
      data['key'] as String,
      data['name'] as String,
      level: data['level'] as String?,
      days: data['days'] as int? ?? 0,
      total: Duration(milliseconds: data['totalMs'] as int? ?? 0),
      lastAt: last == 0 ? null : DateTime.fromMillisecondsSinceEpoch(last),
    );
  }
}

class ClubPeerEligibility {
  final bool allowed;
  final int validUntilMs;
  final ClubPeer? peer;

  const ClubPeerEligibility(this.allowed, this.validUntilMs, [this.peer]);
  factory ClubPeerEligibility.fromJson(Object? value) {
    final data = GroupClient.object(value);
    return ClubPeerEligibility(
      data['allowed'] as bool,
      data['validUntilMs'] as int,
      data['peer'] == null ? null : ClubPeer.fromJson(data['peer']),
    );
  }
}

class ClubProximityActivity {
  final int id, startedAtMs, endedAtMs;
  final String peerKey, peerName;

  const ClubProximityActivity(
    this.id,
    this.peerKey,
    this.peerName,
    this.startedAtMs,
    this.endedAtMs,
  );
  int get durationSeconds => (endedAtMs - startedAtMs) ~/ 1000;
  DateTime get startedAt => DateTime.fromMillisecondsSinceEpoch(startedAtMs);

  factory ClubProximityActivity.fromJson(Object? value) {
    final data = GroupClient.object(value);
    return ClubProximityActivity(
      data['id'] as int,
      data['peerKey'] as String,
      data['peerName'] as String,
      data['startedAtMs'] as int,
      data['endedAtMs'] as int,
    );
  }
}

class ClubProximityDayHistory {
  final List<ClubProximityActivity> records;
  final int matchedObservations, unmatchedObservations;
  const ClubProximityDayHistory(
    this.records,
    this.matchedObservations,
    this.unmatchedObservations,
  );

  factory ClubProximityDayHistory.fromJson(Object? value) {
    final data = GroupClient.object(value);
    final counts = GroupClient.object(data['observations']);
    final matched = counts['matched'] as int;
    final unmatched = counts['unmatched'] as int;
    if (matched < 0 || unmatched < 0) {
      throw const FormatException('잘못된 관측 집계');
    }
    return ClubProximityDayHistory(
      GroupClient.listOf(data['records'], ClubProximityActivity.fromJson),
      matched,
      unmatched,
    );
  }
}

class ClubObservationResult {
  final int id;
  final bool matched;
  const ClubObservationResult(this.id, this.matched);
  factory ClubObservationResult.fromJson(Object? value) {
    final data = GroupClient.object(value);
    return ClubObservationResult(data['id'] as int, data['matched'] as bool);
  }
}

/// 기존 GroupClient를 사용하여 실제 로그인 세션을 전달한다.
/// observerId나 회원 ID는 앱에서 보내지 않는다. 동호회와 무관하게 계정 하나로 동작한다.
class ClubProximityApi {
  final GroupClient transport;
  const ClubProximityApi(this.transport);

  List<String> _path(String action) => ['proximity', ...action.split('/')];

  static bool _enabled(Object? data) =>
      GroupClient.object(data)['enabled'] as bool;

  /// 이 계정이 함께 운동하기를 켜 두었는지. 직접 끄기 전까지 서버에 남는다.
  Future<bool> enabled() =>
      transport.request('GET', _path('setting'), _enabled);

  Future<void> setEnabled(bool value) =>
      transport.request('PUT', _path('setting'), (data) {
        if (_enabled(data) != value) {
          throw const FormatException('설정 응답 오류');
        }
      }, body: {'enabled': value});

  Future<ClubProximityLease> start() =>
      transport.request('POST', _path('start'), ClubProximityLease.fromJson);

  Future<void> stop(String ownToken) =>
      transport.request('POST', _path('stop'), (data) {
        if (GroupClient.object(data)['stopped'] != true) {
          throw const FormatException('중지 응답 오류');
        }
      }, body: {'ownToken': ownToken});

  Future<void> requireActive(String ownToken) =>
      transport.request('POST', _path('status'), (data) {
        if (GroupClient.object(data)['active'] != true) {
          throw const FormatException('참여 상태 응답 오류');
        }
      }, body: {'ownToken': ownToken});

  Future<ClubPeerEligibility> checkPeer(String ownToken, String peerToken) =>
      transport.request(
        'POST',
        _path('peers/check'),
        ClubPeerEligibility.fromJson,
        body: {'ownToken': ownToken, 'peerToken': peerToken},
      );

  Future<ClubObservationResult> observe(
    String ownToken,
    ProximitySession<String> session,
  ) => transport.request(
    'POST',
    _path('observations'),
    ClubObservationResult.fromJson,
    body: {
      'ownToken': ownToken,
      'peerToken': session.participantId,
      'startedAtMs': session.startedAt.millisecondsSinceEpoch,
      'endedAtMs': session.endedAt.millisecondsSinceEpoch,
    },
  );

  Future<List<ClubProximityActivity>> history({
    DateTime? day,
  }) => transport.request(
    'GET',
    _path('history'),
    (data) => GroupClient.listOf(data, ClubProximityActivity.fromJson),
    query: day == null
        ? null
        : {
            'fromMs':
                '${DateTime(day.year, day.month, day.day).millisecondsSinceEpoch}',
            'toMs':
                '${DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch}',
          },
  );

  Future<ClubProximityDayHistory> dayHistory(DateTime day) => transport.request(
    'GET',
    _path('history/summary'),
    ClubProximityDayHistory.fromJson,
    query: {
      'fromMs':
          '${DateTime(day.year, day.month, day.day).millisecondsSinceEpoch}',
      'toMs':
          '${DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch}',
    },
  );
}

class ClubProximityOutboxTransport implements ClubOutboxTransport {
  final ClubProximityApi api;
  const ClubProximityOutboxTransport(this.api);

  @override
  Future<void> stop(String token) async {
    try {
      await api.stop(token);
    } on GroupRequestException catch (error) {
      throw ClubOutboxFailure(error.statusCode);
    }
  }

  @override
  Future<bool> observe(String token, ProximitySession<String> session) async {
    try {
      return (await api.observe(token, session)).matched;
    } on GroupRequestException catch (error) {
      throw ClubOutboxFailure(error.statusCode);
    }
  }
}
