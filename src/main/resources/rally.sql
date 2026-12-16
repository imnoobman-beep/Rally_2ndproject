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
