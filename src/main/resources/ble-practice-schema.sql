-- BLE 4차 실습 전용. 기존 회원/동호회 및 다른 탭의 데이터는 변경하지 않는다.
-- 반복 실행해도 기존 실습 이력이 보존된다.
CREATE DATABASE IF NOT EXISTS rally CHARACTER SET utf8mb4;
USE rally;

CREATE TABLE IF NOT EXISTS ble_practice_session (
    id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    observer_id INT NOT NULL,
    participant_id INT NOT NULL,
    started_at_ms BIGINT NOT NULL,
    ended_at_ms BIGINT NOT NULL,
    created_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    -- 동일 관측의 재전송을 하나의 레코드로 처리한다.
    UNIQUE KEY uq_ble_practice_observation (observer_id, participant_id, started_at_ms, ended_at_ms),
    KEY ix_ble_practice_observer (observer_id, ended_at_ms),
    CONSTRAINT chk_ble_practice_observer CHECK (observer_id IN (101, 102)),
    CONSTRAINT chk_ble_practice_participant CHECK (participant_id IN (101, 102)),
    CONSTRAINT chk_ble_practice_distinct CHECK (observer_id <> participant_id),
    CONSTRAINT chk_ble_practice_time CHECK (
        started_at_ms > 0 AND ended_at_ms <= 253402300799999
        AND ended_at_ms >= started_at_ms AND ended_at_ms - started_at_ms >= 10000
    )
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
