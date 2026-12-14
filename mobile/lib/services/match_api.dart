import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

class MatchApi {
  static const String baseUrl = 'http://localhost:8080/rally-mvc/api/matches';

  // 1. 경기 목록 조회
  static Future<List<dynamic>> fetchMatches() async {
    try {
      final res = await http.get(Uri.parse(baseUrl));
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        return data is List ? data : [];
      }
    } catch (e) {
      debugPrint('경기 목록 조회 실패: $e');
    }
    return [];
  }

  // 2. 새 경기 등록
  static Future<bool> createMatch(Map<String, dynamic> body) async {
    try {
      final res = await http.post(
        Uri.parse(baseUrl),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode(body),
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('경기 등록 실패: $e');
      return false;
    }
  }

  // 2-1. 예정된 경기 수정
  static Future<bool> updateMatch(int id, Map<String, dynamic> body) async {
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/$id'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode(body),
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('경기 수정 실패: $e');
      return false;
    }
  }

  // 3. 스코어 입력 및 완료 처리
  static Future<bool> finishMatch(
    int id,
    int myScore,
    int opponentScore,
  ) async {
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/$id/result'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({'myScore': myScore, 'opponentScore': opponentScore}),
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('스코어 저장 실패: $e');
      return false;
    }
  }

  // 4. 경기 삭제
  static Future<bool> deleteMatch(int id) async {
    try {
      final res = await http.delete(Uri.parse('$baseUrl/$id'));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('경기 삭제 실패: $e');
      return false;
    }
  }

  // 5. 카카오 장소 검색
  static Future<List<dynamic>> searchPlaces(String query) async {
    if (query.trim().isEmpty) return [];
    try {
      final uri = Uri.parse(
        '$baseUrl/places?query=${Uri.encodeComponent(query)}',
      );
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        return data['documents'] ?? [];
      }
    } catch (e) {
      debugPrint('장소 검색 실패: $e');
    }
    return [];
  }
}
