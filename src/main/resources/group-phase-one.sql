-- Apply after the existing four group schema files. No seeded or replaced rows.
USE rally;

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

CREATE OR REPLACE VIEW group_event_participant AS
    SELECT event_id, actor, FALSE AS guest FROM group_club_attendance
    UNION ALL
    SELECT r.event_id, a.actor, TRUE
    FROM group_recruitment_rules r
    JOIN group_application a ON a.recruitment_id = r.recruitment_id AND a.status = 'APPROVED'
    WHERE r.event_id IS NOT NULL;
