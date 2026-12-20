DROP DATABASE IF EXISTS rally;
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
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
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
  join_date DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- 초기 관리자 및 테스트 계정 등록
INSERT INTO member (id, pw, nickname, name, email, role, provider)
VALUES
  ('admin', '1234', '관리자', '관리자', 'admin@rally.com', 'ADMIN', 'LOCAL'),
  ('test', '1234', '테스트유저', '테스트유저', 'test@rally.com', 'USER', 'LOCAL');

SELECT * FROM member;

USE rally;

-- 1. 기존 match_entry 테이블에 등록자 ID, 시설 유형(체육관/학교/운동장), 종료 시각 컬럼 추가
ALTER TABLE match_entry
  ADD COLUMN host_id VARCHAR(50) DEFAULT 'test',
  ADD COLUMN venue_type VARCHAR(20) DEFAULT '체육관',
  ADD COLUMN end_time VARCHAR(20) DEFAULT '';

-- 2. 경기 참가 테이블 (경기참가 탭에서 신청/확정 관리)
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
