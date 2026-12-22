import 'dart:convert';

import '../services/api_endpoint.dart';
import '../services/session_client.dart'
    if (dart.library.js_interop) '../services/session_client_web.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// Real administrator API; uses the same authenticated session as login.
class LiveAdminRepository implements AdminRepository {
  @override
  bool get isDemo => false;
  String _key(AdminKind kind) => kind.name.toUpperCase();
  String _s(Map m, String key) => m[key]?.toString() ?? '';
  Future<dynamic> _request(
    String path, {
    String method = 'GET',
    Map<String, String>? body,
  }) async {
    final uri = Uri.parse('$rallyApi/admin/$path');
    final headers = {'Content-Type': 'application/json; charset=UTF-8'};
    final request = switch (method) {
      'POST' => sessionClient.post(
        uri,
        headers: headers,
        body: jsonEncode(body ?? {}),
      ),
      'PUT' => sessionClient.put(
        uri,
        headers: headers,
        body: jsonEncode(body ?? {}),
      ),
      'DELETE' => sessionClient.delete(uri),
      _ => sessionClient.get(uri),
    };
    final response = await request.timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw StateError('관리자 로그인 세션 또는 권한을 확인해 주세요.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        '관리자 API 요청 실패 (${response.statusCode}). 서버 로그와 DB 설정을 확인해 주세요.',
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  AdminRecord _record(AdminKind kind, Map m) => AdminRecord(
    id: _s(m, 'id'),
    kind: kind,
    title: _s(m, 'title'),
    status: _s(m, 'status'),
    owner: _s(m, 'owner'),
    detail: _s(m, 'detail'),
    role: _s(m, 'role'),
    originalDetail: _s(m, 'originalDetail'),
  );
  @override
  Future<List<AdminRecord>> list(AdminKind kind) async =>
      (await _request('records?kind=${_key(kind)}') as List)
          .map((m) => _record(kind, m as Map))
          .toList();
  Future<Map<String, int?>> summary() async =>
      (await _request('summary') as Map).map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toInt()),
      );
  @override
  Future<AdminRecord> create(
    AdminKind kind,
    String title,
    String detail,
  ) async {
    final m = await _request(
      'records/${_key(kind)}',
      method: 'POST',
      body: {'title': title, 'detail': detail},
    ) as Map;
    return AdminRecord(
      id: _s(m, 'id'),
      kind: kind,
      title: title,
      detail: detail,
      status: _s(m, 'status'),
    );
  }

  @override
  Future<AdminRecord> save(AdminRecord record) async {
    await _request(
      'records/${_key(record.kind)}/${Uri.encodeComponent(record.id)}',
      method: 'PUT',
      body: {
        'title': record.title,
        'detail': record.detail,
        'status': record.status,
        'role': record.role,
      },
    );
    return record;
  }

  Future<void> deleteMember(String id) async {
    await _request('members/${Uri.encodeComponent(id)}', method: 'DELETE');
  }

  @override
  Future<AdminRecord> retryAnalysis(String id) async =>
      throw StateError('AI 재시도 미연동');
  @override
  Future<MonitorSnapshot> monitor() async {
    final m = await _request('monitor') as Map;
    const names = {
      'HOST_CPU_PERCENT': '서버 CPU',
      'JVM_CPU_PERCENT': 'JVM CPU',
      'HOST_RAM_PERCENT': '서버 RAM',
      'DISK_USED_PERCENT': '디스크 사용률',
      'JVM_HEAP_USED_MB': 'JVM 힙 사용량',
      'JVM_HEAP_MAX_MB': 'JVM 힙 최대',
    };
    final metrics = (m['metrics'] as List).map((x) {
      final row = x as Map;
      final name = _s(row, 'name'), unit = _s(row, 'unit');
      return Metric(
        names[name] ?? name,
        (row['value'] as num?)?.toDouble(),
        unit,
        max: unit == '%' ? 100 : null,
      );
    }).toList();
    metrics.add(const Metric('GPU', null, '%'));
    return MonitorSnapshot(
      metrics,
      (m['health'] as List).map((x) {
        final row = x as Map;
        return ServiceHealth(
          _s(row, 'name'),
          _s(row, 'status'),
          _s(row, 'message'),
        );
      }).toList(),
      DateTime.parse(_s(m, 'checkedAt')).toLocal(),
    );
  }

  @override
  Future<List<AdminLog>> logs({required bool audit}) async {
    final rows = await _request('logs?audit=$audit') as List;
    return rows.map((x) {
      final r = x as Map;
      final raw = r['created_at'];
      final time = raw is num
          ? DateTime.fromMillisecondsSinceEpoch(raw.toInt())
          : DateTime.parse(raw.toString()).toLocal();
      return AdminLog(
        id: _s(r, 'id'),
        time: time,
        source: _s(r, audit ? 'actor_id' : 'source'),
        level: audit ? 'INFO' : _s(r, 'log_level'),
        type: _s(r, audit ? 'action_type' : 'error_type'),
        message: audit
            ? '${_s(r, 'target_type')} ${_s(r, 'target_id')} · ${_s(r, 'before_status')} → ${_s(r, 'after_status')}'
            : _s(r, 'error_message'),
        requestId: _s(r, 'request_id'),
        detail: _s(r, 'source_method'),
        resolved: audit || r['resolved'] == true || r['resolved'] == 1,
      );
    }).toList();
  }

  @override
  Future<void> resolveLog(AdminLog log) async {
    await _request(
      'logs/${Uri.encodeComponent(log.id)}/resolve',
      method: 'POST',
    );
  }
}
