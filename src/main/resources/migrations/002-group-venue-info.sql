-- 적용 전 모임 기본 테이블이 존재해야 한다.
USE rally;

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
