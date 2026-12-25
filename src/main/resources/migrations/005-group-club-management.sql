USE rally;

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
