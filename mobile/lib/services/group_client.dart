import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_endpoint.dart';
import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';

class GroupClient {
  const GroupClient({this.client, String? baseUrl, String? demoActor})
    // Keep the public named argument while resolving the platform URL lazily.
    // ignore: prefer_initializing_formals
    : _baseUrl = baseUrl,
      demoActor =
          demoActor ?? const String.fromEnvironment('RALLY_GROUP_DEMO_ACTOR');

  final http.Client? client;
  final String? _baseUrl;
  String get baseUrl => _baseUrl ?? rallyApi;
  final String demoActor;

  Future<T> request<T>(
    String method,
    List<String> path,
    T Function(Object?) parse, {
    Map<String, Object?>? body,
    Map<String, String>? query,
    int expectedStatus = 200,
  }) async {
    final session = client ?? sessionClient;
    try {
      final base = Uri.parse(baseUrl);
      final request = http.Request(
        method,
        base.replace(
          pathSegments: [
            ...base.pathSegments.where((segment) => segment.isNotEmpty),
            'groups',
            ...path,
          ],
          queryParameters: query,
        ),
      );
      if (demoActor.isNotEmpty) {
        request.headers['X-Rally-Demo-Actor'] = demoActor;
      }
      if (body != null) {
        request.headers['Content-Type'] = 'application/json; charset=UTF-8';
        request.body = jsonEncode(body);
      }
      final response = await session
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != expectedStatus) {
        throw GroupRequestException(
          _errorMessage(response),
          statusCode: response.statusCode,
        );
      }
      return parse(jsonDecode(utf8.decode(response.bodyBytes)));
    } on TimeoutException {
      throw const GroupRequestException('서버 응답이 늦습니다. 다시 시도해 주세요.');
    } on http.ClientException {
      throw const GroupRequestException('서버에 연결할 수 없습니다.');
    } on FormatException {
      throw const GroupRequestException('서버 응답을 읽을 수 없습니다.');
    }
  }

  String _errorMessage(http.Response response) {
    if (response.statusCode < 500) {
      try {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (data case {'message': final String message}) return message;
      } on FormatException {
        // 서버가 일반 오류 페이지를 보낸 경우 공통 문구를 표시한다.
      }
    }
    return switch (response.statusCode) {
      400 => '입력 내용을 확인해 주세요.',
      401 => '로그인 후 이용할 수 있습니다.',
      403 => '이 작업을 할 권한이 없습니다.',
      404 => '요청한 정보를 찾을 수 없습니다.',
      409 => '상태가 바뀌었습니다. 새로고침한 후 다시 시도해 주세요.',
      _ => '요청을 처리하지 못했습니다. 다시 시도해 주세요.',
    };
  }

  static List<T> listOf<T>(Object? value, T Function(Object?) parse) {
    if (value is! List) throw const FormatException('Expected a list');
    return value.map(parse).toList();
  }

  static Map<String, dynamic> object(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Expected an object');
    }
    return value;
  }
}

class GroupRequestException implements Exception {
  const GroupRequestException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  bool get isAuthorizationFailure => statusCode == 401 || statusCode == 403;
}
