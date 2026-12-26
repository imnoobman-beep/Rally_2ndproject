import 'dart:convert';

import 'session_client.dart'
    if (dart.library.js_interop) 'session_client_web.dart';
import 'analysis_api.dart';

typedef Report = Map<String, dynamic>;

abstract interface class ResultSource {
  Future<Report> load(String id);
}

class ServerResults implements ResultSource {
  const ServerResults();

  @override
  Future<Report> load(String id) async {
    final uri = Uri.parse(
      '${AnalysisApi.baseUrl}/${Uri.encodeComponent(id)}/result',
    );
    final response = await sessionClient
        .get(uri)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 401) throw const ResultIssue('다시 로그인해 주세요.');
    if (response.statusCode == 404) {
      throw const ResultIssue('저장된 분석 결과를 찾을 수 없어요.');
    }
    if (response.statusCode != 200) throw const ResultIssue('결과를 불러오지 못했어요.');
    return checkedReport(jsonDecode(utf8.decode(response.bodyBytes)) as Report);
  }
}

Report checkedReport(Report data) {
  if (data['statistics']?['players'] is! Map ||
      (data['statistics']['players'] as Map).isEmpty) {
    throw const ResultIssue('표시할 선수 기록이 없어요.');
  }
  return data;
}

class ResultIssue implements Exception {
  final String message;
  const ResultIssue(this.message);
}
