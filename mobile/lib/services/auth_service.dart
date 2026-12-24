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

  /// 앱을 다시 켰을 때 서버에 남아 있는 로그인을 이어 간다.
  static Future<void> restoreLogin() async {
    try {
      await restoreSessionCookie();
      final res = await sessionClient
          .get(Uri.parse('$baseUrl/me'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200 || currentUser != null) return;
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data['success'] == true && data['user'] != null) {
        currentUser = Map<String, dynamic>.from(data['user']);
      }
    } catch (e) {
      debugPrint('로그인 유지 확인 실패: ${e.runtimeType}');
    }
  }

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

  /// Resolve a Kakao access token on the server, never trust an app-supplied ID.
  static Future<AuthResult> loginWithKakaoToken(String token) async {
    try {
      final res = await sessionClient
          .post(
            Uri.parse('$baseUrl/social/kakao'),
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode({'accessToken': token}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data['success'] == true && data['user'] != null) {
          currentUser = Map<String, dynamic>.from(data['user']);
        }
        return Map<String, dynamic>.from(data);
      }
      return {'success': false, 'message': '카카오 서버 응답 오류 (${res.statusCode})'};
    } catch (_) {
      return {'success': false, 'message': '카카오 인증 서버 연결에 실패했습니다.'};
    }
  }

  static Future<Map<String, String>> oauthKeys() async {
    final response = await sessionClient
        .get(Uri.parse('$baseUrl/oauth/keys'))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw StateError('OAuth configuration');
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    return data.map((key, value) => MapEntry(key.toString(), value.toString()));
  }

  static Future<AuthResult> loginWithProviderToken(
    String provider,
    Map<String, String> tokens,
  ) async {
    try {
      final response = await sessionClient
          .post(
            Uri.parse('$baseUrl/social/$provider'),
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode(tokens),
          )
          .timeout(const Duration(seconds: 25));
      if (response.statusCode == 200) {
        final data = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(response.bodyBytes)),
        );
        if (data['success'] == true && data['user'] != null) {
          currentUser = Map<String, dynamic>.from(data['user']);
        }
        return data;
      }
      return {
        'success': false,
        'message': '인증 서버 응답 오류 (${response.statusCode})',
      };
    } catch (_) {
      return {'success': false, 'message': '인증 서버 연결에 실패했습니다.'};
    }
  }

  static Future<AuthResult> socialLogin({
    required String id,
    required String name,
    required String provider,
  }) async {
    if (provider == 'KAKAO_TOKEN') return loginWithKakaoToken(id);
    try {
      // The verified server endpoint rotates the session after authentication.
      // Use the same credential-aware client for browser and native login.
      final res = await sessionClient.post(
        Uri.parse('$baseUrl/social'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({
          'accessToken': id.trim(),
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
      final res = await sessionClient.get(Uri.parse(baseUrl));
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
      final res = await sessionClient.put(
        Uri.parse('$baseUrl/${Uri.encodeComponent(targetId)}/role'),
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
      final res = await sessionClient.delete(
        Uri.parse('$baseUrl/${Uri.encodeComponent(targetId)}'),
      );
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
