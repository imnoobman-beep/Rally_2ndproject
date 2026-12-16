-- Run after group-phase-one.sql. Existing data is kept.
USE rally;

CREATE TABLE IF NOT EXISTS group_club_post (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    category VARCHAR(12) NOT NULL,
    title VARCHAR(120) NOT NULL,
    body VARCHAR(3000) NOT NULL,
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
