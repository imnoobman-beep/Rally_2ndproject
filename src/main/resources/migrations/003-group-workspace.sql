-- 적용 전 모임 기본 테이블이 존재해야 한다.
USE rally;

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
