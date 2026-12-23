-- 동호회 근접 활동 추가/업그레이드 스키마. 기존 데이터는 삭제하지 않는다.
USE rally;

CREATE TABLE IF NOT EXISTS group_proximity_lease (
    token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    club_id BIGINT NOT NULL,
    actor VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
    issued_at_ms BIGINT NOT NULL,
    expires_at_ms BIGINT NOT NULL,
    stopped_at_ms BIGINT NULL,
    INDEX ix_proximity_lease_actor (club_id, actor, expires_at_ms),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    CHECK (expires_at_ms > issued_at_ms),
    CHECK (stopped_at_ms IS NULL OR (stopped_at_ms >= issued_at_ms AND stopped_at_ms <= expires_at_ms))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_proximity_observation (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    observer_token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    peer_token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    started_at_ms BIGINT NOT NULL,
    ended_at_ms BIGINT NOT NULL,
    UNIQUE KEY uq_proximity_observation (observer_token, peer_token, started_at_ms, ended_at_ms),
    INDEX ix_proximity_observation_club (club_id, observer_token, peer_token),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    FOREIGN KEY (observer_token) REFERENCES group_proximity_lease(token),
    FOREIGN KEY (peer_token) REFERENCES group_proximity_lease(token),
    CHECK (observer_token <> peer_token AND ended_at_ms - started_at_ms >= 10000)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_proximity_activity (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    club_id BIGINT NOT NULL,
    observation_a BIGINT NOT NULL,
    observation_b BIGINT NOT NULL,
    started_at_ms BIGINT NOT NULL,
    ended_at_ms BIGINT NOT NULL,
    UNIQUE KEY uq_proximity_activity_pair (observation_a, observation_b),
    KEY ix_proximity_activity_b (observation_b),
    INDEX ix_proximity_activity_club (club_id, ended_at_ms),
    FOREIGN KEY (club_id) REFERENCES group_club(id),
    FOREIGN KEY (observation_a) REFERENCES group_proximity_observation(id),
    FOREIGN KEY (observation_b) REFERENCES group_proximity_observation(id),
    CHECK (observation_a < observation_b AND ended_at_ms - started_at_ms >= 10000)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- Upgrade the experimental one-to-one constraint without deleting existing rows.
DROP PROCEDURE IF EXISTS rally_upgrade_group_proximity_pairs;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_group_proximity_pairs()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'uq_proximity_activity_pair'
    ) THEN
        ALTER TABLE group_proximity_activity
            ADD UNIQUE KEY uq_proximity_activity_pair (observation_a, observation_b);
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'ix_proximity_activity_b'
    ) THEN
        ALTER TABLE group_proximity_activity ADD KEY ix_proximity_activity_b (observation_b);
    END IF;
    IF EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'uq_proximity_activity_a'
    ) THEN
        ALTER TABLE group_proximity_activity DROP INDEX uq_proximity_activity_a;
    END IF;
    IF EXISTS (
        SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'group_proximity_activity'
          AND INDEX_NAME = 'uq_proximity_activity_b'
    ) THEN
        ALTER TABLE group_proximity_activity DROP INDEX uq_proximity_activity_b;
    END IF;
END$$
DELIMITER ;
CALL rally_upgrade_group_proximity_pairs();
DROP PROCEDURE rally_upgrade_group_proximity_pairs;

-- Recover reciprocal intersections omitted by the former one-to-one matcher.
INSERT INTO group_proximity_activity
    (club_id, observation_a, observation_b, started_at_ms, ended_at_ms)
SELECT a.club_id, a.id, b.id,
       GREATEST(a.started_at_ms, b.started_at_ms), LEAST(a.ended_at_ms, b.ended_at_ms)
FROM group_proximity_observation a
JOIN group_proximity_observation b ON b.club_id = a.club_id
    AND a.id < b.id AND a.observer_token = b.peer_token AND a.peer_token = b.observer_token
LEFT JOIN group_proximity_activity saved ON saved.observation_a = a.id AND saved.observation_b = b.id
WHERE saved.id IS NULL
    AND LEAST(a.ended_at_ms, b.ended_at_ms) - GREATEST(a.started_at_ms, b.started_at_ms) >= 10000
ORDER BY a.id, b.id;
