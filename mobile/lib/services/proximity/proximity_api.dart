import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'proximity_session.dart';

/// 서버가 DB 저장 후 반환한 관측 기록.
class SavedProximitySession {
  final int id;
  final int observerId;
  final ProximitySession<int> session;

  const SavedProximitySession({
    required this.id,
    required this.observerId,
    required this.session,
  });

  factory SavedProximitySession.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('잘못된 활동 이력 응답입니다.');
    }
    int readInt(String key) {
      final field = value[key];
      if (field is! int) throw FormatException('잘못된 응답 필드: $key');
      return field;
    }

    final id = readInt('id');
    final observerId = readInt('observerId');
    final participantId = readInt('participantId');
    final startedAtMs = readInt('startedAtMs');
    final endedAtMs = readInt('endedAtMs');
    final durationMs = readInt('durationMs');
    if (id <= 0 ||
        ![101, 102].contains(observerId) ||
        ![101, 102].contains(participantId) ||
        observerId == participantId ||
        startedAtMs <= 0 ||
        endedAtMs > 253402300799999 ||
        endedAtMs - startedAtMs < 10000 ||
        durationMs != endedAtMs - startedAtMs) {
      throw const FormatException('활동 이력 값이 올바르지 않습니다.');
    }
    return SavedProximitySession(
      id: id,
      observerId: observerId,
      session: ProximitySession<int>(
        participantId: participantId,
        startedAt: DateTime.fromMillisecondsSinceEpoch(
          startedAtMs,
          isUtc: true,
        ),
        endedAt: DateTime.fromMillisecondsSinceEpoch(endedAtMs, isUtc: true),
      ),
    );
  }
}

class ProximityApiException implements Exception {
  final String message;
  const ProximityApiException(this.message);

  @override
  String toString() => message;
}

/// BLE 실습용 HTTP API. 본 앱의 로그인/모임 API와 분리한다.
class ProximityApi {
  final Uri _baseUri;
  final http.Client _client;

  ProximityApi({required String baseUrl, http.Client? client})
    : _baseUri = Uri.parse(baseUrl),
      _client = client ?? http.Client();

  Uri get _endpoint => _baseUri.replace(
    pathSegments: [
      ..._baseUri.pathSegments.where((segment) => segment.isNotEmpty),
      'practice',
      'proximity',
    ],
  );

  Future<SavedProximitySession> save(
    int observerId,
    ProximitySession<int> session,
  ) async {
    final start = session.startedAt.millisecondsSinceEpoch;
    final end = session.endedAt.millisecondsSinceEpoch;

    // Dart 객체를 API 요청 JSON으로 변환한다.
    final body = jsonEncode({
      'observerId': observerId,
      'participantId': session.participantId,
      'startedAtMs': start,
      'endedAtMs': end,
    });

    final json = await _request(
      () => _client.post(
        _endpoint,
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: body,
      ),
    );
    final saved = SavedProximitySession.fromJson(json);
    // 서버가 요청과 다른 이력을 반환했다면 성공으로 처리하지 않는다.
    if (saved.observerId != observerId ||
        saved.session.participantId != session.participantId ||
        saved.session.startedAt.millisecondsSinceEpoch != start ||
        saved.session.endedAt.millisecondsSinceEpoch != end) {
      throw const ProximityApiException('서버 저장 응답이 요청과 일치하지 않습니다.');
    }
    return saved;
  }

  Future<List<SavedProximitySession>> history(int observerId) async {
    final json = await _request(
      () => _client.get(
        _endpoint.replace(queryParameters: {'observerId': '$observerId'}),
      ),
    );
    if (json is! List) throw const FormatException('잘못된 활동 이력 목록입니다.');

    final sessions = json.map(SavedProximitySession.fromJson).toList();
    if (sessions.any((record) => record.observerId != observerId)) {
      throw const ProximityApiException('다른 참가자의 이력이 반환되었습니다.');
    }
    return sessions;
  }

  Future<Object?> _request(Future<http.Response> Function() send) async {
    try {
      final response = await send().timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw ProximityApiException(switch (response.statusCode) {
          400 => '서버가 활동 이력의 입력값을 거부했습니다.',
          404 => '실습 API를 찾을 수 없습니다. ble-practice 프로필과 서버 재배포를 확인하세요.',
          _ => '서버 요청 실패 (HTTP ${response.statusCode})',
        });
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw const ProximityApiException('서버 응답 시간이 초과되었습니다.');
    } on http.ClientException {
      throw const ProximityApiException('서버에 연결할 수 없습니다.');
    } on FormatException {
      throw const ProximityApiException('서버 응답을 읽을 수 없습니다.');
    }
  }

  void close() => _client.close();
}
