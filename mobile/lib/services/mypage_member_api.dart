import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart';

class MyPageProfileException implements Exception {
  const MyPageProfileException(this.message);
  final String message;
}

class MyPageProfileCancelled implements Exception {
  const MyPageProfileCancelled();
}

class MyPageMemberApi {
  static const _fields = <String, String>{
    'name': 'name',
    'nickname': 'nickname',
    'email': 'email',
    'address': 'address',
    'birthday': 'birthDate',
    'interests': 'interests',
    'intro': 'intro',
  };
  static Iterable<String> get profileKeys => _fields.keys;

  static Map<String, dynamic> profileFromUser(Map<String, dynamic> user) => {
    for (final entry in _fields.entries)
      entry.key: (user[entry.value] ?? '').toString(),
  };

  static Map<String, String> _changes(
    Map<String, dynamic> before,
    Map<String, dynamic> after,
  ) => {
    for (final entry in _fields.entries)
      if ((before[entry.key] ?? '').toString().trim() !=
          (after[entry.key] ?? '').toString().trim())
        entry.value: (after[entry.key] ?? '').toString().trim(),
  };

  static bool hasChanges(
    Map<String, dynamic> before,
    Map<String, dynamic> after,
  ) => _changes(before, after).isNotEmpty;

  static Future<void> save(
    String memberId,
    String password,
    Map<String, dynamic> values,
    Map<String, dynamic> before,
  ) async {
    final sessionUser = AuthService.currentUser;
    if (sessionUser == null || memberId != AuthService.currentId) {
      throw const MyPageProfileException('로그인한 회원을 확인할 수 없습니다.');
    }
    if (password.trim().isEmpty) {
      throw const MyPageProfileException('현재 비밀번호를 입력해 주세요.');
    }
    final changes = _changes(before, values);
    if (changes.isEmpty) return;
    try {
      final response = await http
          .put(
            Uri.parse('${AuthService.baseUrl}/profile'),
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode({
              'id': memberId,
              'pw': password.trim(),
              ...changes,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 404) {
        throw const MyPageProfileException(
          '회원정보 API가 없습니다. STS에서 Tomcat을 다시 배포해 주세요.',
        );
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200 ||
          body is! Map ||
          body['success'] != true ||
          body['user'] is! Map) {
        throw MyPageProfileException(
          body is Map
              ? (body['message'] ?? '회원정보 수정에 실패했습니다.').toString()
              : '회원정보 수정에 실패했습니다.',
        );
      }
      if (!identical(AuthService.currentUser, sessionUser) ||
          memberId != AuthService.currentId) {
        throw const MyPageProfileException('로그인 회원이 바뀌었습니다. 다시 확인해 주세요.');
      }
      AuthService.currentUser = {
        ...sessionUser,
        ...Map<String, dynamic>.from(body['user'] as Map),
      };
    } on MyPageProfileException {
      rethrow;
    } on TimeoutException {
      throw const MyPageProfileException(
        '서버 응답 시간이 초과되었습니다. DB 반영 여부를 확인해 주세요.',
      );
    } catch (_) {
      throw const MyPageProfileException(
        '회원정보 API 연결에 실패했습니다. Tomcat과 서버 로그를 확인해 주세요.',
      );
    }
  }
}
