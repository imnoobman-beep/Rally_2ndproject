-- RALLY 모임 탭 설치·갱신 단일 진입점 (MySQL 8.4).
-- 기존 rally 공용 DB에 이 파일 전체를 실행한다. 반복 실행 가능하며 기존 데이터를 삭제하지 않는다.
-- 신규 DB는 공용 rally.sql로 회원·경기·영상 분석 기본 테이블을 먼저 설치한다.
-- 모임 테스트 데이터는 별도 group-demo-seed.sql로 최초 한 번만 선택 적용한다.
-- 회원 급수·경력, 경기 점수 버전 및 match_journal의 연동 호환 갱신을 포함한다.
-- 새 변경은 최신 CREATE 정의와 information_schema 기반 멱등 갱신으로 이 파일에만 누적한다.
-- 상세 변경 이력: group-schema-history.md 및 Git.

CREATE DATABASE IF NOT EXISTS rally CHARACTER SET utf8mb4;
USE rally;

-- 기존 /api/groups 경로 호환용

CREATE TABLE IF NOT EXISTS group_post (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(120) NOT NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 모집 기본 정보

CREATE TABLE IF NOT EXISTS group_recruitment (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(120) NOT NULL,
    recruitment_type VARCHAR(20) NOT NULL,
    starts_at_utc DATETIME(3) NOT NULL,
    location_name VARCHAR(120) NOT NULL,
    venue_info JSON NULL,
    capacity INT NOT NULL,
    description VARCHAR(1000) NOT NULL DEFAULT ''
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 동호회 기본 정보

CREATE TABLE IF NOT EXISTS group_club (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(120) NOT NULL,
    region VARCHAR(120) NOT NULL,
    venue VARCHAR(120) NOT NULL,
    venue_info JSON NULL,
    schedule_label VARCHAR(120) NOT NULL,
    description VARCHAR(1000) NOT NULL DEFAULT '',
    owner VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    closed_at DATETIME(3) NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_recruitment (
    recruitment_id BIGINT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    INDEX (club_id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 모집 등록자와 신청

CREATE TABLE IF NOT EXISTS group_recruitment_owner (
    recruitment_id BIGINT PRIMARY KEY,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_application (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    recruitment_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    status VARCHAR(16) NOT NULL,
    message VARCHAR(200) NULL,
    UNIQUE (recruitment_id, actor),
    INDEX (recruitment_id, status),
    INDEX (actor),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 회원·공지·일정·참석

CREATE TABLE IF NOT EXISTS group_club_member (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    status VARCHAR(16) NOT NULL,
    message VARCHAR(200) NULL,
    staff BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (club_id, actor),
    INDEX (actor),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_notice (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    title VARCHAR(120) NOT NULL,
    body VARCHAR(1000) NOT NULL,
    created_at DATETIME(3) NULL,
    edited_at DATETIME(3) NULL,
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_event (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    title VARCHAR(120) NOT NULL,
    starts_at_utc DATETIME(3) NOT NULL,
    ends_at_utc DATETIME(3) NULL,
    venue VARCHAR(120) NOT NULL,
    venue_info JSON NULL,
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_attendance (
    event_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    PRIMARY KEY (event_id, actor),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- Optional place snapshots. Keep legacy text and all existing records.
DROP PROCEDURE IF EXISTS rally_upgrade_group_venue_info;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_venue_info()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club' AND COLUMN_NAME = 'venue_info') THEN
        ALTER TABLE group_club ADD COLUMN venue_info JSON NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_event' AND COLUMN_NAME = 'venue_info') THEN
        ALTER TABLE group_club_event ADD COLUMN venue_info JSON NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_recruitment' AND COLUMN_NAME = 'venue_info') THEN
        ALTER TABLE group_recruitment ADD COLUMN venue_info JSON NULL;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_venue_info();
DROP PROCEDURE rally_upgrade_group_venue_info;

-- 운영 조건 및 신청·참가 조회 뷰

CREATE TABLE IF NOT EXISTS group_club_profile (
    club_id BIGINT PRIMARY KEY,
    weekday_mask INT NOT NULL,
    activity_period VARCHAR(16) NOT NULL,
    monthly_fee INT,
    join_terms VARCHAR(500) NOT NULL,
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_event_rules (
    event_id BIGINT PRIMARY KEY,
    event_type VARCHAR(20) NOT NULL,
    deadline_utc DATETIME(3) NOT NULL,
    capacity INT NOT NULL,
    fee INT NOT NULL,
    cancelled BOOLEAN NOT NULL DEFAULT FALSE,
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_recruitment_rules (
    recruitment_id BIGINT PRIMARY KEY,
    event_id BIGINT,
    deadline_utc DATETIME(3) NOT NULL,
    fee INT NOT NULL,
    game_format VARCHAR(24) NOT NULL DEFAULT '',
    court_status VARCHAR(16) NOT NULL DEFAULT '',
    minimum_players INT,
    lifecycle VARCHAR(16) NOT NULL DEFAULT 'ACTIVE',
    INDEX (event_id, lifecycle),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_membership_source (
    member_id BIGINT PRIMARY KEY,
    recruitment_id BIGINT NOT NULL,
    INDEX (recruitment_id),
    FOREIGN KEY (member_id) REFERENCES group_club_member(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_membership_past_application (
    recruitment_id BIGINT NOT NULL,
    member_id BIGINT NOT NULL,
    status VARCHAR(16) NOT NULL,
    PRIMARY KEY (recruitment_id, member_id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id),
    FOREIGN KEY (member_id) REFERENCES group_club_member(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE OR REPLACE VIEW group_post_applicant AS
    SELECT id, recruitment_id, actor, status FROM group_application
    UNION ALL
    SELECT m.id, s.recruitment_id, m.actor, IF(m.status = 'MEMBER', 'APPROVED', m.status)
    FROM group_club_member m JOIN group_membership_source s ON s.member_id = m.id
    UNION ALL
    SELECT m.id, h.recruitment_id, m.actor, h.status
    FROM group_membership_past_application h JOIN group_club_member m ON m.id = h.member_id
    WHERE NOT EXISTS (SELECT 1 FROM group_membership_source s
        WHERE s.member_id = h.member_id AND s.recruitment_id = h.recruitment_id);

-- 004: 한 사람이 같은 일정에 회원·게스트로 중복 등록되어도 한 번만 집계합니다.
CREATE OR REPLACE VIEW group_event_participant AS
    SELECT event_id, actor, MAX(guest) AS guest FROM (
        SELECT event_id, actor, FALSE AS guest FROM group_club_attendance
        UNION ALL
        SELECT r.event_id, a.actor, TRUE AS guest
        FROM group_recruitment_rules r
        JOIN group_application a ON a.recruitment_id = r.recruitment_id AND a.status = 'APPROVED'
        WHERE r.event_id IS NOT NULL
    ) AS participants
    GROUP BY event_id, actor;

-- 게시판·출석·관심·알림·회비

CREATE TABLE IF NOT EXISTS group_club_post (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    category VARCHAR(12) NOT NULL,
    title VARCHAR(120) NOT NULL,
    body VARCHAR(3000) NOT NULL,
    image_data MEDIUMBLOB NULL,
    created_at DATETIME(3) NOT NULL,
    edited_at DATETIME(3),
    INDEX (club_id, id),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_comment (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    post_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    body VARCHAR(500) NOT NULL,
    created_at DATETIME(3) NOT NULL,
    FOREIGN KEY (post_id) REFERENCES group_club_post(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_event_checkin (
    event_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    attendance VARCHAR(10) NOT NULL,
    PRIMARY KEY (event_id, actor),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_saved_club (
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    club_id BIGINT NOT NULL,
    PRIMARY KEY (actor, club_id),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_saved_recruitment (
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    recruitment_id BIGINT NOT NULL,
    PRIMARY KEY (actor, recruitment_id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_inbox (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    kind VARCHAR(16) NOT NULL,
    title VARCHAR(180) NOT NULL,
    club_id BIGINT,
    recruitment_id BIGINT,
    reminder_key VARCHAR(96),
    created_at DATETIME(3) NOT NULL,
    read_at DATETIME(3),
    UNIQUE (actor, reminder_key),
    INDEX (actor, id),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_fee_batch (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    batch_key VARCHAR(24) NOT NULL,
    event_id BIGINT,
    title VARCHAR(180) NOT NULL,
    due_on DATE NOT NULL,
    UNIQUE (club_id, batch_key),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_fee_line (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    batch_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    amount INT NOT NULL,
    paid_at DATETIME(3),
    UNIQUE (batch_id, actor),
    INDEX (actor),
    FOREIGN KEY (batch_id) REFERENCES group_fee_batch(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_ledger (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    direction VARCHAR(7) NOT NULL,
    title VARCHAR(120) NOT NULL,
    amount INT NOT NULL,
    booked_on DATE NOT NULL,
    request_key CHAR(32) NOT NULL,
    UNIQUE (club_id, request_key),
    INDEX (club_id, booked_on),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 파트너 추천·교류전·리그

CREATE TABLE IF NOT EXISTS group_partner_preference (
    actor VARCHAR(191) COLLATE utf8mb4_bin PRIMARY KEY,
    location_hint VARCHAR(120) NOT NULL,
    game_format VARCHAR(24) NOT NULL,
    activity_period VARCHAR(16) NOT NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_competition (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    host_club_id BIGINT NOT NULL,
    title VARCHAR(120) NOT NULL,
    kind VARCHAR(12) NOT NULL,
    starts_at_utc DATETIME(3) NOT NULL,
    venue VARCHAR(120) NOT NULL,
    state VARCHAR(16) NOT NULL,
    UNIQUE (host_club_id, title, starts_at_utc),
    FOREIGN KEY (host_club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_competition_club (
    competition_id BIGINT NOT NULL,
    club_id BIGINT NOT NULL,
    status VARCHAR(16) NOT NULL,
    PRIMARY KEY (competition_id, club_id),
    INDEX (club_id, competition_id),
    FOREIGN KEY (competition_id) REFERENCES group_competition(id),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_competition_fixture (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    competition_id BIGINT NOT NULL,
    round_number INT NOT NULL,
    first_club_id BIGINT NOT NULL,
    second_club_id BIGINT NOT NULL,
    first_score INT,
    second_score INT,
    UNIQUE (competition_id, first_club_id, second_club_id),
    FOREIGN KEY (competition_id, first_club_id) REFERENCES group_competition_club(competition_id, club_id),
    FOREIGN KEY (competition_id, second_club_id) REFERENCES group_competition_club(competition_id, club_id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 근접 활동 (회원 동의 기반, 계정 단위)
-- club_id는 동호회별로 켜던 때의 기록에만 있습니다. 계정 단위 기록은 NULL입니다.

-- 회원이 직접 끌 때까지 유지되는 함께 운동하기 설정. 행이 없으면 꺼진 상태입니다.
CREATE TABLE IF NOT EXISTS group_proximity_setting (
    actor VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin PRIMARY KEY,
    enabled BOOLEAN NOT NULL,
    updated_at DATETIME(3) NOT NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_proximity_lease (
    token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    club_id BIGINT NULL,
    actor VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
    issued_at_ms BIGINT NOT NULL,
    expires_at_ms BIGINT NOT NULL,
    stopped_at_ms BIGINT NULL,
    INDEX ix_proximity_lease_actor (club_id, actor, expires_at_ms),
    INDEX ix_proximity_lease_account (actor, expires_at_ms),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    CHECK (expires_at_ms > issued_at_ms),
    CHECK (stopped_at_ms IS NULL OR (stopped_at_ms >= issued_at_ms AND stopped_at_ms <= expires_at_ms))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_proximity_observation (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NULL,
    observer_token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    peer_token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    started_at_ms BIGINT NOT NULL,
    ended_at_ms BIGINT NOT NULL,
    UNIQUE KEY uq_proximity_observation (observer_token, peer_token, started_at_ms, ended_at_ms),
    INDEX ix_proximity_observation_club (club_id, observer_token, peer_token),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    FOREIGN KEY (observer_token) REFERENCES group_proximity_lease(token),
    FOREIGN KEY (peer_token) REFERENCES group_proximity_lease(token),
    CHECK (observer_token <> peer_token AND ended_at_ms - started_at_ms >= 10000)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_proximity_activity (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NULL,
    observation_a BIGINT NOT NULL,
    observation_b BIGINT NOT NULL,
    started_at_ms BIGINT NOT NULL,
    ended_at_ms BIGINT NOT NULL,
    UNIQUE KEY uq_proximity_activity_pair (observation_a, observation_b),
    KEY ix_proximity_activity_b (observation_b),
    INDEX ix_proximity_activity_club (club_id, ended_at_ms),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    FOREIGN KEY (observation_a) REFERENCES group_proximity_observation(id),
    FOREIGN KEY (observation_b) REFERENCES group_proximity_observation(id),
    CHECK (observation_a < observation_b AND ended_at_ms - started_at_ms >= 10000)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- Upgrade the experimental one-to-one constraint without deleting existing rows.
DROP PROCEDURE IF EXISTS rally_upgrade_group_proximity_pairs;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_proximity_pairs()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'uq_proximity_activity_pair'
    ) THEN
        ALTER TABLE group_proximity_activity
            ADD UNIQUE KEY uq_proximity_activity_pair (observation_a, observation_b);
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'ix_proximity_activity_b'
    ) THEN
        ALTER TABLE group_proximity_activity ADD KEY ix_proximity_activity_b (observation_b);
    END IF;
    IF EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'uq_proximity_activity_a'
    ) THEN
        ALTER TABLE group_proximity_activity DROP INDEX uq_proximity_activity_a;
    END IF;
    IF EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'uq_proximity_activity_b'
    ) THEN
        ALTER TABLE group_proximity_activity DROP INDEX uq_proximity_activity_b;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_proximity_pairs();
DROP PROCEDURE rally_upgrade_group_proximity_pairs;

-- Recover reciprocal intersections omitted by the former one-to-one matcher.
INSERT INTO group_proximity_activity
    (club_id, observation_a, observation_b, started_at_ms, ended_at_ms)
SELECT a.club_id, a.id, b.id,
       GREATEST(a.started_at_ms, b.started_at_ms), LEAST(a.ended_at_ms, b.ended_at_ms)
FROM group_proximity_observation a
JOIN group_proximity_observation b ON b.club_id <=> a.club_id
    AND a.id < b.id AND a.observer_token = b.peer_token AND a.peer_token = b.observer_token
LEFT JOIN group_proximity_activity saved ON saved.observation_a = a.id AND saved.observation_b = b.id
WHERE saved.id IS NULL
    AND LEAST(a.ended_at_ms, b.ended_at_ms) - GREATEST(a.started_at_ms, b.started_at_ms) >= 10000
ORDER BY a.id, b.id;

-- Optional event end time and single, bounded board image. Legacy values stay NULL.
DROP PROCEDURE IF EXISTS rally_upgrade_group_workspace;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_workspace()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_event' AND COLUMN_NAME = 'ends_at_utc') THEN
        ALTER TABLE group_club_event ADD COLUMN ends_at_utc DATETIME(3) NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_post' AND COLUMN_NAME = 'image_data') THEN
        ALTER TABLE group_club_post ADD COLUMN image_data MEDIUMBLOB NULL;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_workspace();
DROP PROCEDURE rally_upgrade_group_workspace;

-- 005: 공지 작성·수정 시각과 동호회 운영 종료 시각. 기존 공지의 작성 시각은 알 수 없으므로 NULL로 둡니다.
DROP PROCEDURE IF EXISTS rally_upgrade_group_club_management;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_club_management()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_notice' AND COLUMN_NAME = 'created_at') THEN
        ALTER TABLE group_club_notice ADD COLUMN created_at DATETIME(3) NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_notice' AND COLUMN_NAME = 'edited_at') THEN
        ALTER TABLE group_club_notice ADD COLUMN edited_at DATETIME(3) NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club' AND COLUMN_NAME = 'closed_at') THEN
        ALTER TABLE group_club ADD COLUMN closed_at DATETIME(3) NULL;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_club_management();
DROP PROCEDURE rally_upgrade_group_club_management;

-- 006: 신청 메시지와 확정자 대화. 기존 신청의 메시지는 NULL로 둡니다.
CREATE TABLE IF NOT EXISTS group_recruitment_talk (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    recruitment_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    body VARCHAR(500) NOT NULL,
    created_at DATETIME(3) NOT NULL,
    INDEX (recruitment_id, id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

DROP PROCEDURE IF EXISTS rally_upgrade_group_application_message;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_application_message()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_application' AND COLUMN_NAME = 'message') THEN
        ALTER TABLE group_application ADD COLUMN message VARCHAR(200) NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_member' AND COLUMN_NAME = 'message') THEN
        ALTER TABLE group_club_member ADD COLUMN message VARCHAR(200) NULL;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_application_message();
DROP PROCEDURE rally_upgrade_group_application_message;

-- 007: 회원 급수·구력, 일정 대기 신청, 동호회 운영진.
CREATE TABLE IF NOT EXISTS group_event_waitlist (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    event_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    created_at DATETIME(3) NOT NULL,
    UNIQUE (event_id, actor),
    INDEX (actor),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

DROP PROCEDURE IF EXISTS rally_upgrade_group_roles_and_levels;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_roles_and_levels()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_club_member' AND COLUMN_NAME = 'staff') THEN
        ALTER TABLE group_club_member ADD COLUMN staff BOOLEAN NOT NULL DEFAULT FALSE;
    END IF;
    -- 회원 테이블은 rally.sql이 만듭니다. 아직 없으면 rally.sql의 최신 정의에 이 열들이 포함됩니다.
    IF EXISTS (SELECT 1 FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'member') THEN
        IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'member' AND COLUMN_NAME = 'local_grade') THEN
            ALTER TABLE member ADD COLUMN local_grade VARCHAR(10) NULL;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'member' AND COLUMN_NAME = 'national_grade') THEN
            ALTER TABLE member ADD COLUMN national_grade VARCHAR(10) NULL;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'member' AND COLUMN_NAME = 'playing_since') THEN
            ALTER TABLE member ADD COLUMN playing_since SMALLINT NULL;
        END IF;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_roles_and_levels();
DROP PROCEDURE rally_upgrade_group_roles_and_levels;

-- 경기 점수와 활동 기록 (match-score-journal.sql과 같은 내용). 008의 연동 기능과 경기 목록 조회에 필요하다.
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

-- 008: 모임 활동과 경기·영상 분석 연결, 모임 참가자의 구장 리뷰.
-- 경기와 영상 분석의 원본은 match_entry, analysis_job(rally.sql)이며 여기에는 연결 정보만 둡니다.
-- 원본 경기나 분석이 삭제되면 연결도 함께 삭제됩니다.
CREATE TABLE IF NOT EXISTS group_match_link (
    match_id BIGINT PRIMARY KEY,
    event_id BIGINT NULL,
    recruitment_id BIGINT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    created_here BOOLEAN NOT NULL,
    created_at DATETIME(3) NOT NULL,
    INDEX (event_id),
    INDEX (recruitment_id),
    CHECK ((event_id IS NULL) <> (recruitment_id IS NULL)),
    FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE,
    FOREIGN KEY (event_id) REFERENCES group_club_event(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- actor는 영상을 올린 회원, subject는 분석된 선수입니다. 서로 다르면 subject가 동의해야 공유됩니다.
CREATE TABLE IF NOT EXISTS group_analysis_link (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    analysis_id BIGINT NOT NULL,
    match_id BIGINT NULL,
    event_id BIGINT NULL,
    recruitment_id BIGINT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    subject VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    shared BOOLEAN NOT NULL DEFAULT FALSE,
    subject_agreed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at DATETIME(3) NOT NULL,
    UNIQUE (analysis_id),
    INDEX (match_id),
    INDEX (event_id),
    INDEX (recruitment_id),
    INDEX (actor),
    INDEX (subject),
    CHECK ((match_id IS NOT NULL) + (event_id IS NOT NULL) + (recruitment_id IS NOT NULL) = 1),
    FOREIGN KEY (analysis_id) REFERENCES analysis_job(id) ON DELETE CASCADE,
    FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE,
    FOREIGN KEY (event_id) REFERENCES group_club_event(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 장소는 일정(group_club_event)의 값을 사용합니다. 출석이 확인된 참가자만 일정마다 한 번 작성합니다.
CREATE TABLE IF NOT EXISTS group_venue_review (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    event_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    rating TINYINT NOT NULL,
    content VARCHAR(1000) NOT NULL,
    created_at DATETIME(3) NOT NULL,
    UNIQUE (event_id, actor),
    CHECK (rating BETWEEN 1 AND 5),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 009: 함께 운동하기를 동호회별에서 계정 단위로 변경. 기존 기록의 club_id는 그대로 둡니다.
DROP PROCEDURE IF EXISTS rally_upgrade_group_proximity_account;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_proximity_account()
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_lease'
          AND COLUMN_NAME = 'club_id' AND IS_NULLABLE = 'NO') THEN
        ALTER TABLE group_proximity_lease MODIFY COLUMN club_id BIGINT NULL;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_observation'
          AND COLUMN_NAME = 'club_id' AND IS_NULLABLE = 'NO') THEN
        ALTER TABLE group_proximity_observation MODIFY COLUMN club_id BIGINT NULL;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND COLUMN_NAME = 'club_id' AND IS_NULLABLE = 'NO') THEN
        ALTER TABLE group_proximity_activity MODIFY COLUMN club_id BIGINT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_lease'
          AND INDEX_NAME = 'ix_proximity_lease_account') THEN
        ALTER TABLE group_proximity_lease ADD INDEX ix_proximity_lease_account (actor, expires_at_ms);
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_proximity_account();
DROP PROCEDURE rally_upgrade_group_proximity_account;

-- 최초 개발용 더미 초기화 이력: 구조 갱신이나 사용자 데이터 수정·삭제와 별개로 보존한다.
CREATE TABLE IF NOT EXISTS group_demo_initialization (
    seed_key VARCHAR(64) PRIMARY KEY,
    reference_kst DATETIME(3) NULL,
    initialized_at_utc DATETIME(3) NOT NULL,
    origin VARCHAR(16) NOT NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
