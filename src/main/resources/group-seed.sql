-- 개발 DB에서만 선택 실행. 실제 테스트용 로그인 ID를 명시한다.
-- 기존 회원 계정을 생성하거나 변경하지 않는다.
SET @group_seed_login_id = NULL;
USE rally;

DROP PROCEDURE IF EXISTS rally_seed_group_test;
DELIMITER $$
CREATE PROCEDURE rally_seed_group_test()
SQL SECURITY INVOKER
seed: BEGIN
    DECLARE actor_key VARCHAR(191);
    DECLARE club_key BIGINT;
    DECLARE event_key BIGINT;
    DECLARE post_key BIGINT;
    DECLARE event_starts DATETIME(3);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    IF @group_seed_login_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM member WHERE BINARY id = BINARY @group_seed_login_id
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Set group_seed_login_id to an existing test account';
    END IF;
    SET actor_key = CONCAT('user:', @group_seed_login_id);
    START TRANSACTION;
    IF EXISTS (SELECT 1 FROM group_club
        WHERE owner = actor_key AND name = '[SQL TEST] 랠리 동호회') THEN
        COMMIT;
        LEAVE seed;
    END IF;
    INSERT INTO group_club (name, region, venue, schedule_label, description, owner)
        VALUES ('[SQL TEST] 랠리 동호회', '테스트 지역', '테스트 체육관',
            '토요일 오전', '개발 화면 확인용 가상 동호회', actor_key);
    SET club_key = LAST_INSERT_ID();
    INSERT INTO group_club_profile (club_id, weekday_mask, activity_period, monthly_fee, join_terms)
        VALUES (club_key, 32, 'MORNING', 10000, '개발 테스트용');
    SET event_starts = UTC_TIMESTAMP(3) + INTERVAL 7 DAY;
    INSERT INTO group_club_event (club_id, title, starts_at_utc, venue)
        VALUES (club_key, '[SQL TEST] 정기 운동', event_starts, '테스트 체육관');
    SET event_key = LAST_INSERT_ID();
    INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee)
        VALUES (event_key, 'REGULAR', event_starts - INTERVAL 1 DAY, 8, 0);
    INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, capacity, description)
        VALUES ('[SQL TEST] 신규 회원 모집', 'MEMBER', event_starts, '테스트 체육관', 4, '개발 테스트용');
    SET post_key = LAST_INSERT_ID();
    INSERT INTO group_club_recruitment (recruitment_id, club_id) VALUES (post_key, club_key);
    INSERT INTO group_recruitment_owner (recruitment_id, actor) VALUES (post_key, actor_key);
    INSERT INTO group_recruitment_rules (recruitment_id, deadline_utc, fee)
        VALUES (post_key, event_starts - INTERVAL 1 DAY, 0);
    COMMIT;
END$$
DELIMITER ;
CALL rally_seed_group_test();
DROP PROCEDURE rally_seed_group_test;
SET @group_seed_login_id = NULL;
