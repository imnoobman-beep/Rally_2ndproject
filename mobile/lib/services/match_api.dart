import 'dart:async' as async;
import 'dart:convert';

import 'api_endpoint.dart';
import 'match_score.dart';
import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

class MatchApi {
  static String get baseUrl => '$rallyApi/matches';

  @visibleForTesting
  static http.Client? testClient;

  /// 서버가 로그인한 회원을 확인하도록 로그인 쿠키를 함께 보냅니다.
  static http.Client get _session => testClient ?? sessionClient;

  /// 읽지 못하면 null.
  static async.Future<List<dynamic>?> fetchMatches({
    String memberId = 'test',
  }) => _readMatches(memberId);

  static async.Future<List<dynamic>?> _readMatches(String memberId) async {
    try {
      final uri = Uri.parse(
        '$baseUrl?memberId=${Uri.encodeComponent(memberId)}',
      );
      final res = await _session.get(uri);
      if (res.statusCode != 200) {
        debugPrint('경기 목록 조회 실패: HTTP ${res.statusCode}');
        return null;
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      return data is List ? data : null;
    } catch (e) {
      debugPrint('경기 목록 조회 실패: $e');
    }
    return null;
  }

  static async.Future<({bool ok, int? id})> createMatch(
    Map<String, dynamic> body, {
    bool resolveCalendarId = false,
  }) async {
    final hostId = body['hostId']?.toString() ?? 'test';
    final before = resolveCalendarId ? await _readMatches(hostId) : null;
    try {
      final res = await _session.post(
        Uri.parse(baseUrl),
        headers: <String, String>{
          'Content-Type': 'application/json; charset=UTF-8',
        },
        body: jsonEncode(body),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
        final ok = data['ok'] == true;
        final id = switch (data['id']) {
          int value => value,
          String value => int.tryParse(value),
          _ => null,
        };
        if (!ok || id != null || before == null) return (ok: ok, id: id);
        return (ok: true, id: await _findCreatedMatch(hostId, body, before));
      }
    } catch (e) {
      debugPrint('경기 등록 실패: $e');
    }
    return (ok: false, id: null);
  }

  // Older servers acknowledge creation without returning the new match ID.
  static async.Future<int?> _findCreatedMatch(
    String hostId,
    Map<String, dynamic> body,
    List<dynamic> before,
  ) async {
    final knownIds = {for (final match in before.whereType<Map>()) match['id']};
    final after = await _readMatches(hostId);
    final candidates = after
        ?.whereType<Map>()
        .where(
          (match) =>
              match['id'] is num &&
              !knownIds.contains(match['id']) &&
              match['hostId'] == hostId &&
              match['title'] == body['title'] &&
              match['matchDate'] == body['matchDate'] &&
              match['locationName'] == body['locationName'],
        )
        .toList();
    return candidates?.length == 1
        ? (candidates!.single['id'] as num).toInt()
        : null;
  }

  /// 저장에 성공하면 새 version이, 실패하면 이유가 담깁니다.
  static async.Future<({int? version, bool conflict, String message})>
  saveScore(
    int id,
    MatchScore score, {
    required int version,
    required bool finish,
  }) async {
    final (status, data) = await _put('$id/result', <String, dynamic>{
      'myScore': score.left,
      'opponentScore': score.right,
      'setScores': score.setText,
      'version': version,
      'finish': finish,
    });
    final next = data is Map ? (data['version'] as num?)?.toInt() : null;
    return (
      version: status == 200 ? next : null,
      conflict: status == 409,
      message: _saveError(status),
    );
  }

  /// 로그인 쿠키를 함께 보내 서버가 참여자인지 확인하게 합니다. 연결 실패는 상태 0입니다.
  static async.Future<(int, dynamic)> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await _session
          .put(
            Uri.parse('$baseUrl/$path'),
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      return (
        res.statusCode,
        res.statusCode == 200 ? jsonDecode(utf8.decode(res.bodyBytes)) : null,
      );
    } catch (e) {
      debugPrint('경기 기록 저장 실패: $e');
      return (0, null);
    }
  }

  static String _saveError(int status) => switch (status) {
    401 => '로그인이 끊겼어요. 다시 로그인해 주세요.',
    403 => '이 경기에 참여한 사람만 저장할 수 있어요.',
    404 => '경기를 찾을 수 없어요. 삭제되었을 수 있어요.',
    409 => '경기가 끝난 뒤에 쓸 수 있어요.',
    _ => '저장하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.',
  };

  static async.Future<List<dynamic>?> _readPrivate(String path) async {
    try {
      final res = await _session
          .get(Uri.parse('$baseUrl/$path'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      return data is List ? data : null;
    } catch (e) {
      debugPrint('경기 기록 조회 실패: $e');
      return null;
    }
  }

  /// 읽지 못하면 null.
  static async.Future<List<dynamic>?> fetchActivities(int id) =>
      _readPrivate('$id/activities');
  static async.Future<List<dynamic>?> fetchSelfReviews() =>
      _readPrivate('self-reviews');

  /// 성공하면 null, 실패하면 보여 줄 안내 문구.
  static async.Future<String?> saveActivity(int id, String content) async {
    final (status, _) = await _put('$id/activities', {'content': content});
    return status == 200 ? null : _saveError(status);
  }

  static async.Future<String?> saveSelfReview(
    int id,
    int rating,
    String content,
  ) async {
    final (status, _) = await _put('$id/self-review', {
      'rating': rating,
      'content': content,
    });
    return status == 200 ? null : _saveError(status);
  }

  /// 성공하면 null, 실패하면 보여 줄 안내 문구.
  static async.Future<String?> deleteMatch(int id) async {
    var status = 0;
    try {
      final res = await _session.delete(Uri.parse('$baseUrl/$id'));
      status = res.statusCode;
    } catch (e) {
      debugPrint('경기 삭제 실패: $e');
    }
    return switch (status) {
      200 => null,
      401 => _saveError(401),
      403 => '경기를 등록한 사람만 삭제할 수 있어요.',
      409 => '함께한 참가자의 점수나 기록이 남은 경기는 삭제할 수 없어요.',
      _ => '경기를 삭제하지 못했어요. 다시 시도해 주세요.',
    };
  }

  static async.Future<bool> joinMatch(
    int id, {
    String memberId = 'test',
  }) async {
    try {
      final res = await _session.post(
        Uri.parse(
          '$baseUrl/$id/join?memberId=${Uri.encodeComponent(memberId)}',
        ),
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('경기 참가 신청 실패: $e');
      return false;
    }
  }

  static async.Future<bool> cancelJoin(
    int id, {
    String memberId = 'test',
  }) async {
    try {
      final res = await _session.delete(
        Uri.parse(
          '$baseUrl/$id/join?memberId=${Uri.encodeComponent(memberId)}',
        ),
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('경기 참가 취소 실패: $e');
      return false;
    }
  }

  static async.Future<List<dynamic>> searchPlaces(
    String query, {
    String venueType = '전체',
  }) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/places?query=${Uri.encodeComponent(query)}&venueType=${Uri.encodeComponent(venueType)}',
      );
      final res = await _session.get(uri);
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data is List) return data;
        if (data is Map && data['documents'] is List) {
          return data['documents'] as List<dynamic>;
        }
      }
    } catch (e) {
      debugPrint('장소 검색 실패: $e');
    }
    return <dynamic>[];
  }

  static async.Future<List<dynamic>> fetchReviews({
    String venueType = '전체',
    String keyword = '',
  }) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/reviews?venueType=${Uri.encodeComponent(venueType)}&keyword=${Uri.encodeComponent(keyword)}',
      );
      final res = await _session.get(uri);
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        return data is List ? data : <dynamic>[];
      }
    } catch (e) {
      debugPrint('리뷰 조회 실패: $e');
    }
    return <dynamic>[];
  }

  static async.Future<Map<String, dynamic>> submitReview({
    required int matchId,
    required String memberId,
    required int rating,
    required String content,
  }) async {
    try {
      final res = await _session.post(
        Uri.parse('$baseUrl/$matchId/reviews'),
        headers: <String, String>{
          'Content-Type': 'application/json; charset=UTF-8',
        },
        body: jsonEncode(<String, dynamic>{
          'memberId': memberId,
          'rating': rating,
          'content': content,
        }),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data is Map<String, dynamic>) return data;
      }
      if (res.statusCode == 401) {
        return {'ok': false, 'message': _saveError(401)};
      }
    } catch (e) {
      debugPrint('리뷰 등록 실패: $e');
    }
    return <String, dynamic>{'ok': false, 'message': '리뷰 등록 중 오류가 발생했습니다.'};
  }
}
