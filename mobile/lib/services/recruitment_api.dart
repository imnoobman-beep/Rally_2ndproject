import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

enum RecruitmentType {
  partner('PARTNER', '복식 파트너'),
  guest('GUEST', '게스트'),
  pickup('PICKUP', '번개');

  const RecruitmentType(this.code, this.label);

  final String code;
  final String label;

  static RecruitmentType parse(String code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    throw const FormatException('Unknown recruitment type');
  }
}

class Recruitment {
  const Recruitment({
    required this.id,
    required this.title,
    required this.type,
    required this.startsAt,
    required this.location,
    required this.capacity,
    required this.description,
  });

  factory Recruitment.fromJson(Object? value) {
    if (value case {
      'id': final int id,
      'title': final String title,
      'type': final String type,
      'startsAt': final String startsAt,
      'location': final String location,
      'capacity': final int capacity,
      'description': final String description,
    }) {
      return Recruitment(
        id: id,
        title: title,
        type: RecruitmentType.parse(type),
        startsAt: DateTime.parse(startsAt).toLocal(),
        location: location,
        capacity: capacity,
        description: description,
      );
    }
    throw const FormatException('Invalid recruitment response');
  }

  final int id;
  final String title;
  final RecruitmentType type;
  final DateTime startsAt;
  final String location;
  final int capacity;
  final String description;
}

class RecruitmentApi {
  const RecruitmentApi({this.client, String? baseUrl})
    : _baseUrl = baseUrl ?? _configuredBaseUrl;

  static const _configuredBaseUrl = String.fromEnvironment(
    'RALLY_API_BASE_URL',
    defaultValue: 'http://localhost:8585/rally-mvc/api',
  );

  final http.Client? client;
  final String _baseUrl;

  Uri _uri([int? id]) {
    final base = Uri.parse(_baseUrl);
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        'groups',
        'recruitments',
        if (id != null) '$id',
      ],
    );
  }

  Future<List<Recruitment>> list() =>
      _read((client?.get ?? http.get)(_uri()), 200, (data) {
        if (data is! List) throw const FormatException('Expected a list');
        return data.map(Recruitment.fromJson).toList();
      });

  Future<Recruitment> find(int id) =>
      _read((client?.get ?? http.get)(_uri(id)), 200, Recruitment.fromJson);

  Future<Recruitment> create({
    required String title,
    required RecruitmentType type,
    required DateTime startsAt,
    required String location,
    required int capacity,
    required String description,
  }) => _read(
    (client?.post ?? http.post)(
      _uri(),
      headers: {'Content-Type': 'application/json; charset=UTF-8'},
      body: jsonEncode({
        'title': title,
        'type': type.code,
        'startsAt': startsAt.toUtc().toIso8601String(),
        'location': location,
        'capacity': capacity,
        'description': description,
      }),
    ),
    201,
    Recruitment.fromJson,
  );

  Future<T> _read<T>(
    Future<http.Response> request,
    int expectedStatus,
    T Function(Object?) parse,
  ) async {
    try {
      final response = await request.timeout(const Duration(seconds: 10));
      if (response.statusCode != expectedStatus) {
        throw RecruitmentException(_errorMessage(response));
      }
      return parse(jsonDecode(utf8.decode(response.bodyBytes)));
    } on TimeoutException {
      throw const RecruitmentException('서버 응답이 늦습니다. 잠시 후 다시 시도해 주세요.');
    } on http.ClientException {
      throw const RecruitmentException('서버에 연결할 수 없습니다. 연결을 확인해 주세요.');
    } on FormatException {
      throw const RecruitmentException('서버 응답을 읽을 수 없습니다.');
    }
  }

  String _errorMessage(http.Response response) {
    if (response.statusCode == 400) {
      try {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (data case {'message': final String message}) return message;
      } on FormatException {
        return '모집 글 입력 내용을 확인해 주세요.';
      }
      return '모집 글 입력 내용을 확인해 주세요.';
    }
    if (response.statusCode == 404) return '모집 정보를 찾을 수 없습니다.';
    return '모집 요청을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요.';
  }
}

class RecruitmentException implements Exception {
  const RecruitmentException(this.message);

  final String message;

  @override
  String toString() => message;
}
