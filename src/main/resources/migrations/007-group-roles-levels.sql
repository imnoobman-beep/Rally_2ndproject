USE rally;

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
