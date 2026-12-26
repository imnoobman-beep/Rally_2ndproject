// 관리자 모듈 전용 데이터 계약. 기존 사용자 앱과 독립적으로 사용.
enum AdminSection {
  dashboard('운영 대시보드', '현황 · 통계'),
  members('회원 관리', '회원 · 권한 · 이용 상태'),
  activities('모임·경기 관리', '클럽 · 모집 · 경기 · 대회'),
  server('서버 관리', '성능 · 상태 · AI 작업 · 로그'),
  community('게시판·공지 관리', '게시글 · 신고 · 문의 · 공지'),
  venues('체육관 관리', '시설 · 운영 정보 · 후기'),
  training('체조 및 훈련 루틴', '준비 운동 · 훈련 루틴');

  const AdminSection(this.title, this.subtitle);
  final String title;
  final String subtitle;
}

enum AdminKind {
  member('회원'),
  club('클럽'),
  recruitment('모집'),
  match('경기'),
  competition('대회'),
  post('게시글'),
  comment('댓글'),
  report('신고'),
  inquiry('문의'),
  notice('공지'),
  notification('알림'),
  venue('체육관'),
  review('후기'),
  tactic('준비 운동'),
  drill('훈련 루틴'),
  analysis('AI 작업');

  const AdminKind(this.label);
  final String label;

  List<String> get statuses => switch (this) {
    member => ['ACTIVE', 'SUSPENDED', 'WITHDRAWN'],
    club || venue => ['ACTIVE', 'SUSPENDED', 'CLOSED'],
    recruitment || match || competition => ['OPEN', 'CLOSED', 'CANCELLED'],
    post || comment || review => ['VISIBLE', 'HIDDEN', 'REMOVED'],
    report || inquiry => ['PENDING', 'PROCESSING', 'RESOLVED'],
    notice || tactic || drill => ['DRAFT', 'PUBLISHED', 'ARCHIVED'],
    notification => ['DRAFT', 'SCHEDULED', 'SENT', 'CANCELLED'],
    analysis => ['PENDING', 'PROCESSING', 'COMPLETED', 'FAILED', 'CANCELLED'],
  };

  bool get canCreate =>
      [notice, notification, venue, tactic, drill].contains(this);
}

String statusLabel(String value) =>
    const {
      'UNKNOWN': '미확인',
      'ACTIVE': '정상',
      'SUSPENDED': '제한',
      'WITHDRAWN': '탈퇴',
      'CLOSED': '종료',
      'OPEN': '진행',
      'CANCELLED': '취소',
      'VISIBLE': '공개',
      'HIDDEN': '숨김',
      'REMOVED': '삭제 처리',
      'PENDING': '대기',
      'PROCESSING': '처리 중',
      'RESOLVED': '처리 완료',
      'DRAFT': '초안',
      'PUBLISHED': '게시',
      'ARCHIVED': '보관',
      'SCHEDULED': '예약',
      'SENT': '전송 완료',
      'COMPLETED': '완료',
      'FAILED': '실패',
    }.entries.where((e) => e.key == value).map((e) => e.value).firstOrNull ??
    value;

class AdminRecord {
  const AdminRecord({
    required this.id,
    required this.kind,
    required this.title,
    required this.status,
    this.owner = '',
    this.detail = '',
    this.role = 'USER',
    this.originalDetail = '',
  });
  final String id, title, status, owner, detail, role, originalDetail;
  final AdminKind kind;
  AdminRecord copyWith({
    String? title,
    String? status,
    String? detail,
    String? role,
  }) => AdminRecord(
    id: id,
    kind: kind,
    title: title ?? this.title,
    status: status ?? this.status,
    owner: owner,
    detail: detail ?? this.detail,
    role: role ?? this.role,
    originalDetail: originalDetail,
  );
}

class Metric {
  const Metric(this.name, this.value, this.unit, {this.max});
  final String name, unit;
  final double? value, max;
}

class ServiceHealth {
  const ServiceHealth(this.name, this.status, this.message);
  final String name, status, message;
}

class AdminLog {
  const AdminLog({
    this.id = '',
    required this.time,
    required this.source,
    required this.level,
    required this.type,
    required this.message,
    this.requestId = '',
    this.detail = '',
    this.resolved = false,
  });
  final String id;
  final DateTime time;
  final String source, level, type, message, requestId, detail;
  final bool resolved;
  AdminLog resolve() => AdminLog(
    id: id,
    time: time,
    source: source,
    level: level,
    type: type,
    message: message,
    requestId: requestId,
    detail: detail,
    resolved: true,
  );
}

class MonitorSnapshot {
  const MonitorSnapshot(this.metrics, this.health, this.checkedAt);
  final List<Metric> metrics;
  final List<ServiceHealth> health;
  final DateTime checkedAt;
}
