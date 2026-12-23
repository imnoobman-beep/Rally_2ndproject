-- Rally 관리자 모듈 추가 전용. 기존 rally.sql과 달리 DROP/ALTER/데이터 삭제 없음.
-- MySQL 8.x. rally 데이터베이스가 이미 설치된 환경에서 실행.
USE rally;

-- 1. 성능 측정 기록. 미수집은 NULL 또는 행이 없는 상태로 표현한다.
CREATE TABLE IF NOT EXISTS admin_metric_sample (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  source VARCHAR(40) NOT NULL,
  metric_key VARCHAR(80) NOT NULL,
  metric_value DOUBLE NOT NULL,
  unit VARCHAR(16) NOT NULL,
  sampled_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_admin_metric (source, metric_key, sampled_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 2. 구성 요소 상태 이력.
CREATE TABLE IF NOT EXISTS admin_health_sample (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  service_key VARCHAR(40) NOT NULL,
  status ENUM('UP','DOWN','DEGRADED','UNKNOWN') NOT NULL,
  latency_ms INT UNSIGNED NULL,
  checked_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_admin_health (service_key, checked_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 3. 구조화된 오류 기록. 원본 스택/비밀번호/토큰/영상 경로는 저장하지 않는다.
CREATE TABLE IF NOT EXISTS admin_error_log (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  source VARCHAR(40) NOT NULL,
  log_level ENUM('INFO','WARN','ERROR','CRITICAL') NOT NULL,
  error_type VARCHAR(64) NOT NULL,
  error_message VARCHAR(500) NOT NULL,
  source_method VARCHAR(200) NULL,
  request_id VARCHAR(100) NULL,
  analysis_job_id BIGINT NULL,
  resolved BOOLEAN NOT NULL DEFAULT FALSE,
  resolved_by VARCHAR(50) NULL,
  resolved_at TIMESTAMP(3) NULL,
  created_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_admin_error (resolved, log_level, created_at),
  INDEX idx_admin_error_request (request_id),
  INDEX idx_admin_error_job (analysis_job_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 4. 관리자 활동 기록. 관리자 ID는 향후 서버에서 검증한 세션에서 받는다.
CREATE TABLE IF NOT EXISTS admin_audit_log (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  actor_id VARCHAR(50) NOT NULL,
  action_type VARCHAR(40) NOT NULL,
  target_type VARCHAR(40) NOT NULL,
  target_id VARCHAR(100) NOT NULL,
  before_status VARCHAR(40) NULL,
  after_status VARCHAR(40) NULL,
  created_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_admin_audit (actor_id, created_at),
  INDEX idx_admin_audit_target (target_type, target_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 5. 기존 회원/모임/경기/게시물 등에 대한 관리자 상태 기록.
-- 기존 원본 테이블에는 아직 적용하지 않는다. 향후 도메인 서비스가 제한 상태를 검증해야 한다.
CREATE TABLE IF NOT EXISTS admin_moderation (
  target_type VARCHAR(40) NOT NULL,
  target_id VARCHAR(100) NOT NULL,
  status VARCHAR(40) NOT NULL,
  updated_by VARCHAR(50) NOT NULL,
  updated_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
    ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (target_type, target_id),
  INDEX idx_admin_moderation_status (target_type, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 6. 신규 관리자 콘텐츠: 공지, 알림 초안, 시설, 전술, 훈련.
-- 알림 전송 및 기존 체육관/전술 기능으로 공개하는 동작은 추후 연동한다.
CREATE TABLE IF NOT EXISTS admin_content (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  kind ENUM('NOTICE','NOTIFICATION','VENUE','TACTIC','DRILL') NOT NULL,
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  status VARCHAR(40) NOT NULL,
  created_by VARCHAR(50) NOT NULL,
  updated_by VARCHAR(50) NOT NULL,
  created_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
    ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_admin_content (kind, status, updated_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 7. 신고 및 문의. 본문은 필요한 정보만 저장하고 접근 권한을 제한한다.
CREATE TABLE IF NOT EXISTS admin_ticket (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  kind ENUM('REPORT','INQUIRY') NOT NULL,
  reporter_id VARCHAR(50) NOT NULL,
  target_type VARCHAR(40) NULL,
  target_id VARCHAR(100) NULL,
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  status ENUM('PENDING','PROCESSING','RESOLVED') NOT NULL DEFAULT 'PENDING',
  response TEXT NULL,
  handled_by VARCHAR(50) NULL,
  created_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
    ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_admin_ticket (kind, status, updated_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;