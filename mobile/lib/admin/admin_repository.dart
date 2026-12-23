import 'admin_models.dart';

// 향후 API 구현체로 교체할 경계. 현재 UI는 실제 서버에 연결하지 않는다.
abstract interface class AdminRepository {
  bool get isDemo;
  Future<List<AdminRecord>> list(AdminKind kind);
  Future<AdminRecord> save(AdminRecord record);
  Future<AdminRecord> create(AdminKind kind, String title, String detail);
  Future<AdminRecord> retryAnalysis(String id);
  Future<MonitorSnapshot> monitor();
  Future<List<AdminLog>> logs({required bool audit});
  Future<void> resolveLog(AdminLog log);
}

// 테스트 전용 인메모리 데이터. 실제 사용자, DB, 서버에 영향을 주지 않는다.
class DemoAdminRepository implements AdminRepository {
  @override
  bool get isDemo => true;
  final List<AdminRecord> _records = [
    const AdminRecord(
      id: 'M-001',
      kind: AdminKind.member,
      title: '테스트 회원 A',
      owner: 'demo_user',
      status: 'ACTIVE',
      detail: '2026-12-10 가입 · LOCAL',
    ),
    const AdminRecord(
      id: 'M-002',
      kind: AdminKind.member,
      title: '테스트 회원 B',
      owner: 'demo_partner',
      status: 'SUSPENDED',
      detail: '2026-12-12 가입 · LOCAL',
    ),
    const AdminRecord(
      id: 'M-003',
      kind: AdminKind.member,
      title: '관리자 테스트 계정',
      owner: 'demo_admin',
      status: 'ACTIVE',
      role: 'ADMIN',
    ),
    const AdminRecord(
      id: 'C-001',
      kind: AdminKind.club,
      title: '강서 배드민턴 클럽',
      owner: '테스트 운영자',
      status: 'ACTIVE',
      detail: '서울 · 회원 24명',
    ),
    const AdminRecord(
      id: 'R-001',
      kind: AdminKind.recruitment,
      title: '주말 복식 파트너 모집',
      owner: '테스트 회원 A',
      status: 'OPEN',
      detail: '복식 · 2/4명 신청',
    ),
    const AdminRecord(
      id: 'G-001',
      kind: AdminKind.match,
      title: '토요일 친선 경기',
      owner: '테스트 회원 A',
      status: 'OPEN',
      detail: '예정 경기 · 4명',
    ),
    const AdminRecord(
      id: 'T-001',
      kind: AdminKind.competition,
      title: 'Rally 연습 대회',
      status: 'OPEN',
      detail: '참가 8팀 · 대진표 등록 예정',
    ),
    const AdminRecord(
      id: 'P-001',
      kind: AdminKind.post,
      title: '이번 주 운동 일정',
      owner: '테스트 회원 A',
      status: 'VISIBLE',
      detail: '토요일 오전에 운동합니다.',
    ),
    const AdminRecord(
      id: 'CM-001',
      kind: AdminKind.comment,
      title: '참가하겠습니다',
      owner: '테스트 회원 B',
      status: 'VISIBLE',
      detail: '게시글 P-001 댓글',
    ),
    const AdminRecord(
      id: 'RP-001',
      kind: AdminKind.report,
      title: '모집 정보 확인 요청',
      owner: '테스트 신고자',
      status: 'PENDING',
      detail: '모집 내용 검토 요청',
    ),
    const AdminRecord(
      id: 'Q-001',
      kind: AdminKind.inquiry,
      title: '분석 결과 확인 문의',
      status: 'PENDING',
      detail: '영상 분석 실패 이유 문의',
    ),
    const AdminRecord(
      id: 'N-001',
      kind: AdminKind.notice,
      title: '서버 점검 안내',
      status: 'DRAFT',
      detail: '점검 일정은 추후 공지합니다.',
    ),
    const AdminRecord(
      id: 'AL-001',
      kind: AdminKind.notification,
      title: '공지 알림 초안',
      status: 'DRAFT',
      detail: '대상: 전체 회원 (미전송)',
    ),
    const AdminRecord(
      id: 'V-001',
      kind: AdminKind.venue,
      title: '서남 체육관 (예시)',
      status: 'ACTIVE',
      detail: '서울 · 코트 4면',
    ),
    const AdminRecord(
      id: 'RV-001',
      kind: AdminKind.review,
      title: '시설 이용 후기 (예시)',
      status: 'VISIBLE',
      detail: '코트 관리 상태가 좋습니다.',
    ),
    const AdminRecord(
      id: 'TA-001',
      kind: AdminKind.tactic,
      title: '복식 전후위 공격',
      status: 'PUBLISHED',
      detail: '중급 · 공격 전술',
    ),
    const AdminRecord(
      id: 'DR-001',
      kind: AdminKind.drill,
      title: '스매시 후 전진 훈련',
      status: 'DRAFT',
      detail: '중급 · 반복 10회',
    ),
    const AdminRecord(
      id: 'AI-001',
      kind: AdminKind.analysis,
      title: '스매시 분석 예시',
      owner: '테스트 회원 A',
      status: 'FAILED',
      detail: 'AI_CONNECTION_ERROR · 연결 실패',
    ),
    const AdminRecord(
      id: 'AI-002',
      kind: AdminKind.analysis,
      title: '복식 영상 예시',
      status: 'COMPLETED',
      detail: '처리 시간 42초',
    ),
    const AdminRecord(
      id: 'AI-003',
      kind: AdminKind.analysis,
      title: '풋워크 영상 예시',
      status: 'PENDING',
      detail: '대기 중',
    ),
  ];
  final List<AdminLog> _errors = [
    AdminLog(
      time: DateTime.now(),
      source: 'Python AI',
      level: 'ERROR',
      type: 'AI_CONNECTION_ERROR',
      message: '분석 서버 연결 실패 (예시)',
      requestId: 'AI-001',
      detail: '테스트용 연결 실패 로그',
    ),
    AdminLog(
      time: DateTime.now().subtract(const Duration(minutes: 12)),
      source: 'Spring',
      level: 'ERROR',
      type: 'SQL_ERROR',
      message: 'Unknown column member_id (예시)',
      requestId: 'demo-req-02',
      detail: 'AnalysisDao.write',
    ),
    AdminLog(
      time: DateTime.now().subtract(const Duration(hours: 1)),
      source: '외부 API',
      level: 'WARN',
      type: 'API_TIMEOUT',
      message: '응답 지연 (예시)',
      requestId: 'demo-req-03',
    ),
  ];
  final List<AdminLog> _audit = [];
  int _next = 100;
  @override
  Future<List<AdminRecord>> list(AdminKind kind) async =>
      _records.where((r) => r.kind == kind).toList();
  void _record(String type, String message, String id) {
    _audit.insert(
      0,
      AdminLog(
        time: DateTime.now(),
        source: 'demo_admin',
        level: 'INFO',
        type: type,
        message: message,
        requestId: id,
      ),
    );
  }

  @override
  Future<AdminRecord> save(AdminRecord record) async {
    final i = _records.indexWhere(
      (r) => r.id == record.id && r.kind == record.kind,
    );
    if (i < 0) throw StateError('데이터가 없습니다.');
    final previous = _records[i];
    if (!record.kind.statuses.contains(record.status)) {
      throw StateError('지원하지 않는 상태입니다.');
    }
    if (record.kind == AdminKind.member &&
        previous.owner == 'demo_admin' &&
        (record.role != 'ADMIN' || record.status != 'ACTIVE')) {
      throw StateError('현재 관리자 계정은 제한하거나 권한을 변경할 수 없습니다.');
    }
    if (record.kind == AdminKind.analysis &&
        (previous.status != record.status &&
            !(previous.status == 'PENDING' && record.status == 'CANCELLED'))) {
      throw StateError('대기 중 작업만 취소할 수 있습니다. 재시도는 별도 기능을 사용하세요.');
    }
    if (record.kind == AdminKind.notification && record.status == 'SENT') {
      throw StateError('실제 알림 발송은 아직 연동되지 않았습니다.');
    }
    _records[i] = record;
    _record(
      'UPDATE',
      '${record.kind.label} ${record.title}: ${previous.status} → ${record.status}',
      record.id,
    );
    return record;
  }

  @override
  Future<AdminRecord> create(
    AdminKind kind,
    String title,
    String detail,
  ) async {
    if (!kind.canCreate || title.trim().isEmpty) {
      throw StateError('등록할 수 없습니다.');
    }
    final result = AdminRecord(
      id: 'DEMO-${_next++}',
      kind: kind,
      title: title.trim(),
      detail: detail,
      status: kind.statuses.first,
    );
    _records.add(result);
    _record('CREATE', '${kind.label} 등록: ${result.title}', result.id);
    return result;
  }

  @override
  Future<AdminRecord> retryAnalysis(String id) async {
    final i = _records.indexWhere(
      (r) => r.kind == AdminKind.analysis && r.id == id,
    );
    if (i < 0 || _records[i].status != 'FAILED') {
      throw StateError('실패한 작업만 재시도할 수 있습니다.');
    }
    final result = _records[i].copyWith(
      status: 'PENDING',
      detail: '테스트 재시도 요청 · 실제 분석 미연동',
    );
    _records[i] = result;
    _record('RETRY_ANALYSIS', '테스트 재시도 요청', id);
    return result;
  }

  @override
  Future<MonitorSnapshot> monitor() async => MonitorSnapshot(
    const [
      Metric('CPU', 45, '%', max: 100),
      Metric('RAM', 62, '%', max: 100),
      Metric('GPU', 78, '%', max: 100),
      Metric('디스크', 35, '%', max: 100),
      Metric('API 평균 응답', 125, 'ms'),
      Metric('DB 평균 응답', 12, 'ms'),
      Metric('AI 평균 분석', 42, '초'),
      Metric('동시 AI 작업', 2, '건'),
    ],
    const [
      ServiceHealth('Spring / Tomcat', 'UP', '예시 · 125ms'),
      ServiceHealth('MySQL', 'UP', '예시 · 12ms'),
      ServiceHealth('Python AI', 'DOWN', '예시 · 연결 실패'),
      ServiceHealth('AI 모델', 'UNKNOWN', '예시 · 미확인'),
      ServiceHealth('영상 저장소', 'UP', '예시 · 사용률 35%'),
      ServiceHealth('외부 API', 'DEGRADED', '예시 · 응답 지연'),
    ],
    DateTime.now(),
  );
  @override
  Future<List<AdminLog>> logs({required bool audit}) async =>
      List.unmodifiable(audit ? _audit : _errors);
  @override
  Future<void> resolveLog(AdminLog log) async {
    final i = _errors.indexOf(log);
    if (i < 0) throw StateError('로그가 없습니다.');
    _errors[i] = log.resolve();
    _record('RESOLVE_LOG', '오류 확인 처리', log.requestId);
  }
}
