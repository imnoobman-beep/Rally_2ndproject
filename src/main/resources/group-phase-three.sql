-- Run after group-phase-two.sql. Existing data is kept.
USE rally;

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
