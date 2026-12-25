USE rally;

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
