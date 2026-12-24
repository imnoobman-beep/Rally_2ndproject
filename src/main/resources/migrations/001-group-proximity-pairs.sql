-- 적용 전 group_proximity 테이블이 존재해야 한다.
USE rally;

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
