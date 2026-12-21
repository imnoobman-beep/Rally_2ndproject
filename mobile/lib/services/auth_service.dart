import 'dart:convert';

import 'api_endpoint.dart';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';

typedef AuthResult = Map<String, dynamic>;

class AuthService {
  static String get baseUrl => '$rallyApi/members';

  static Map<String, dynamic>? currentUser;
  static bool get isLoggedIn => currentUser != null;
  static String get currentId => (currentUser?['id'] ?? '').toString();
  static String get currentName => (currentUser?['name'] ?? '').toString();
  static bool get isAdmin => (currentUser?['role'] ?? 'USER') == 'ADMIN';

  static Future<AuthResult> login({
    required String id,
    required String pw,
  }) async {
    try {
      final res = await sessionClient
          .post(
            Uri.parse('$baseUrl/login'),
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode({'id': id.trim(), 'pw': pw.trim()}),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data['success'] == true && data['user'] != null) {
          currentUser = Map<String, dynamic>.from(data['user']);
        }
        return Map<String, dynamic>.from(data);
      }
      return {'success': false, 'message': '서버 응답 오류 (${res.statusCode})'};
    } catch (e) {
      debugPrint('로그인 오류: $e');
      return {'success': false, 'message': 'Tomcat 서버에 연결할 수 없습니다.'};
    }
  }

  static Future<AuthResult> join({
    required String id,
    required String pw,
    required String name,
    String email = '',
    String nickname = '',
    String birthDate = '',
    String postcode = '',
    String address = '',
    String detailAddress = '',
    String interests = '',
    String intro = '',
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/join'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({
          'id': id.trim(),
          'pw': pw.trim(),
          'name': name.trim(),
          'email': email.trim(),
          'nickname': nickname.trim(),
          'birthDate': birthDate.trim(),
          'postcode': postcode.trim(),
          'address': address.trim(),
          'detailAddress': detailAddress.trim(),
          'interests': interests.trim(),
          'intro': intro.trim(),
        }),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        return Map<String, dynamic>.from(data);
      }
      return {'success': false, 'message': '서버 응답 오류 (${res.statusCode})'};
    } catch (e) {
      debugPrint('회원가입 오류: $e');
      return {'success': false, 'message': 'Tomcat 서버에 연결할 수 없습니다.'};
    }
  }

  static Future<AuthResult> socialLogin({
    required String id,
    required String name,
    required String provider,
  }) async {
    try {
      // Do not let an earlier password-login session impersonate a social user.
      if (!await logout()) {
        return {'success': false, 'message': '기존 로그인 세션을 종료할 수 없습니다.'};
      }
      final res = await http.post(
        Uri.parse('$baseUrl/social'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({
          'id': id.trim(),
          'name': name.trim(),
          'provider': provider.trim(),
        }),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data['success'] == true && data['user'] != null) {
          currentUser = Map<String, dynamic>.from(data['user']);
        }
        return Map<String, dynamic>.from(data);
      }
      return {'success': false, 'message': '소셜 서버 오류 (${res.statusCode})'};
    } catch (e) {
      debugPrint('소셜 로그인 오류: $e');
      return {'success': false, 'message': '소셜 로그인 처리에 실패했습니다.'};
    }
  }

  static Future<List<dynamic>> fetchMembers() async {
    try {
      final res = await http.get(Uri.parse(baseUrl));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('회원 목록 조회 오류: $e');
    }
    return [];
  }

  static Future<bool> updateRole(String targetId, String role) async {
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/$targetId/role'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({'role': role}),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> deleteMember(String targetId) async {
    try {
      final res = await http.delete(Uri.parse('$baseUrl/$targetId'));
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> logout() async {
    try {
      final res = await sessionClient
          .post(Uri.parse('$baseUrl/logout'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200 ||
          jsonDecode(utf8.decode(res.bodyBytes))['success'] != true) {
        return false;
      }
      currentUser = null;
      return true;
    } catch (e) {
      debugPrint('로그아웃 오류: $e');
      return false;
    }
  }
}
