-- 신규 설치 및 기존 DB 갱신용: 반복 실행해도 기존 데이터를 삭제하지 않습니다.
CREATE DATABASE IF NOT EXISTS rally CHARACTER SET utf8mb4;
USE rally;

-- 1. 경기 일정 및 결과 테이블
CREATE TABLE IF NOT EXISTS match_entry (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(120) NOT NULL,
  match_date VARCHAR(30) NOT NULL,
  match_type VARCHAR(20) NOT NULL,
  location_name VARCHAR(100) NOT NULL,
  location_address VARCHAR(200),
  latitude DOUBLE,
  longitude DOUBLE,
  status VARCHAR(20) DEFAULT 'SCHEDULED',
  my_score INT DEFAULT 0,
  opponent_score INT DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  host_id VARCHAR(50) DEFAULT 'test',
  venue_type VARCHAR(20) DEFAULT '체육관',
  end_time VARCHAR(20) DEFAULT ''
);

-- 2. 모임 게시글 테이블
CREATE TABLE IF NOT EXISTS group_post (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(120) NOT NULL
);

-- 3. 웜업 가이드 테이블
CREATE TABLE IF NOT EXISTS warmup_item (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(120) NOT NULL
);

-- 4. 프로필 항목 테이블
CREATE TABLE IF NOT EXISTS profile_entry (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(120) NOT NULL
);

-- 5. 개인 기록 테이블
CREATE TABLE IF NOT EXISTS personal_record (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(120) NOT NULL
);

-- 6. 영상 분석 작업 테이블
CREATE TABLE IF NOT EXISTS analysis_job (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  member_id VARCHAR(50),
  title VARCHAR(120) NOT NULL,
  original_name VARCHAR(255),
  video_path VARCHAR(500),
  result_path VARCHAR(500),
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  completed_at DATETIME,
  error_message TEXT
);

-- 7. 회원 테이블 (상세 회원가입 선택 필드 반영 + 패턴 컬럼 제거)
SET @rally_member_new = NOT EXISTS (
  SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = 'member'
);
CREATE TABLE IF NOT EXISTS member (
  id VARCHAR(50) PRIMARY KEY,
  pw VARCHAR(100) NOT NULL,
  nickname VARCHAR(50),
  name VARCHAR(50) NOT NULL,
  email VARCHAR(100) DEFAULT '',
  address VARCHAR(255) DEFAULT '',
  birth_date VARCHAR(20) DEFAULT '',
  interests VARCHAR(255) DEFAULT '',
  intro TEXT,
  role VARCHAR(20) NOT NULL DEFAULT 'USER',
  provider VARCHAR(20) NOT NULL DEFAULT 'LOCAL',
  join_date DATETIME DEFAULT CURRENT_TIMESTAMP,
  local_grade VARCHAR(10) NULL,
  national_grade VARCHAR(10) NULL,
  playing_since SMALLINT NULL -- 배드민턴 시작 연도
);

-- 초기 관리자 및 테스트 계정 등록
-- 기존 DB에는 기본 계정을 다시 생성하지 않습니다. 신규 로컬 개발 DB 전용.
INSERT INTO member (id, pw, nickname, name, email, role, provider)
SELECT 'admin', '1234', '관리자', '관리자', 'admin@rally.com', 'ADMIN', 'LOCAL'
WHERE @rally_member_new;
INSERT INTO member (id, pw, nickname, name, email, role, provider)
SELECT 'test', '1234', '테스트유저', '테스트유저', 'test@rally.com', 'USER', 'LOCAL'
WHERE @rally_member_new;
SET @rally_member_new = NULL;

-- 기존 테이블에서 빠진 컬럼만 추가 (MySQL 8.x).
DROP PROCEDURE IF EXISTS rally_upgrade_match_entry;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_match_entry()
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'host_id') THEN
    ALTER TABLE match_entry ADD COLUMN host_id VARCHAR(50) DEFAULT 'test';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'venue_type') THEN
    ALTER TABLE match_entry ADD COLUMN venue_type VARCHAR(20) DEFAULT '체육관';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'end_time') THEN
    ALTER TABLE match_entry ADD COLUMN end_time VARCHAR(20) DEFAULT '';
  END IF;
END$$
DELIMITER ;
CALL rally_upgrade_match_entry();
DROP PROCEDURE rally_upgrade_match_entry;

-- 경기 참가자 테이블
CREATE TABLE IF NOT EXISTS match_participant (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  match_id BIGINT NOT NULL,
  member_id VARCHAR(50) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'JOINED',
  joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_match_member (match_id, member_id),
  CONSTRAINT fk_participant_match FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE
);

-- 3. 배드민턴장 리뷰 테이블 (지정 시간 경과 후 작성 & 전체 회원 공개)
CREATE TABLE IF NOT EXISTS venue_review (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  match_id BIGINT NOT NULL,
  member_id VARCHAR(50) NOT NULL,
  location_name VARCHAR(100) NOT NULL,
  location_address VARCHAR(200) DEFAULT '',
  venue_type VARCHAR(20) DEFAULT '체육관',
  rating INT NOT NULL,
  content TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_review_match_member (match_id, member_id),
  CONSTRAINT fk_review_match FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE
);

-- 점수판과 참여자별 기록 (match-score-journal.sql과 같은 내용)
DROP PROCEDURE IF EXISTS rally_upgrade_match_score;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_match_score()
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'set_scores') THEN
    ALTER TABLE match_entry ADD COLUMN set_scores VARCHAR(60) NOT NULL DEFAULT '';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'score_version') THEN
    ALTER TABLE match_entry ADD COLUMN score_version INT NOT NULL DEFAULT 0;
  END IF;
END$$
DELIMITER ;
CALL rally_upgrade_match_score();
DROP PROCEDURE rally_upgrade_match_score;

-- kind: ACTIVITY = 참여자끼리 보는 활동 기록, SELF = 본인만 보는 자기 리뷰
CREATE TABLE IF NOT EXISTS match_journal (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  match_id BIGINT NOT NULL,
  member_id VARCHAR(50) NOT NULL,
  kind VARCHAR(10) NOT NULL,
  rating INT NULL,
  content TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_journal_match_member (match_id, member_id, kind),
  KEY ix_journal_member (member_id, kind),
  CONSTRAINT fk_journal_match FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE
);
