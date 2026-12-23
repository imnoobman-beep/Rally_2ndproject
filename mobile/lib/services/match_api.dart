import 'dart:async' as async;
import 'dart:convert';

import 'api_endpoint.dart';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show debugPrint;

class MatchApi {
  static String get baseUrl => '$rallyApi/matches';

  static async.Future<List<dynamic>> fetchMatches({
    String memberId = 'test',
  }) async => await _readMatches(memberId) ?? [];

  static async.Future<List<dynamic>?> _readMatches(String memberId) async {
    try {
      final uri = Uri.parse(
        '$baseUrl?memberId=${Uri.encodeComponent(memberId)}',
      );
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        return data is List ? data : null;
      }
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
      final res = await http.post(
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

  static async.Future<bool> finishMatch(
    int id,
    int myScore,
    int opponentScore,
  ) async {
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/$id/result'),
        headers: <String, String>{
          'Content-Type': 'application/json; charset=UTF-8',
        },
        body: jsonEncode(<String, int>{
          'myScore': myScore,
          'opponentScore': opponentScore,
        }),
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('스코어 저장 실패: $e');
      return false;
    }
  }

  static async.Future<bool> deleteMatch(int id) async {
    try {
      final res = await http.delete(Uri.parse('$baseUrl/$id'));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('경기 삭제 실패: $e');
      return false;
    }
  }

  static async.Future<bool> joinMatch(
    int id, {
    String memberId = 'test',
  }) async {
    try {
      final res = await http.post(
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
      final res = await http.delete(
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
      final res = await http.get(uri);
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
      final res = await http.get(uri);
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
      final res = await http.post(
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
    } catch (e) {
      debugPrint('리뷰 등록 실패: $e');
    }
    return <String, dynamic>{'ok': false, 'message': '리뷰 등록 중 오류가 발생했습니다.'};
  }
}
