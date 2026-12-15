USE rally;

CREATE TABLE IF NOT EXISTS group_club (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(120) NOT NULL,
    region VARCHAR(120) NOT NULL,
    venue VARCHAR(120) NOT NULL,
    schedule_label VARCHAR(120) NOT NULL,
    description VARCHAR(1000) NOT NULL DEFAULT '',
    owner VARCHAR(191) COLLATE utf8mb4_bin NOT NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_recruitment (
    recruitment_id BIGINT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    INDEX (club_id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
