USE rally;

CREATE TABLE IF NOT EXISTS group_club_member (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    status VARCHAR(16) NOT NULL,
    UNIQUE (club_id, actor),
    INDEX (actor),
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_notice (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    title VARCHAR(120) NOT NULL,
    body VARCHAR(1000) NOT NULL,
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_event (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    title VARCHAR(120) NOT NULL,
    starts_at_utc DATETIME(3) NOT NULL,
    venue VARCHAR(120) NOT NULL,
    FOREIGN KEY (club_id) REFERENCES group_club(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_club_attendance (
    event_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    PRIMARY KEY (event_id, actor),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
