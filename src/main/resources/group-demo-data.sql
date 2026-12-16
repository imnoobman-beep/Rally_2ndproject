-- Local demo fixtures for RALLY groups. Run after rally.sql.
-- The first successful execution sets the sample dates. Later calls preserve edits and deletions.
USE rally;
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS group_demo_seed_state (
    seed_name VARCHAR(64) PRIMARY KEY,
    completed_at DATETIME(3)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

DELIMITER $$
DROP PROCEDURE IF EXISTS rally_seed_group_demo_v1$$
CREATE PROCEDURE rally_seed_group_demo_v1()
SQL SECURITY INVOKER
seed: BEGIN
    DECLARE inserted_at DATETIME(3);
    DECLARE now_utc DATETIME(3);
    DECLARE today_kst DATE;
    DECLARE han_river, nam_san, morning_club BIGINT;
    DECLARE past_event, next_event, guest_event, cancelled_event BIGINT;
    DECLARE membership_request, member_post, guest_post, partner_post, pickup_post, full_post BIGINT;
    DECLARE board_post, dues_batch, split_batch BIGINT;
    DECLARE occurrence INT DEFAULT 0;
    DECLARE event_start DATETIME(3);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    INSERT INTO group_demo_seed_state (seed_name, completed_at) VALUES ('group-demo-v1', NULL)
        ON DUPLICATE KEY UPDATE seed_name = group_demo_seed_state.seed_name;
    SELECT completed_at INTO inserted_at FROM group_demo_seed_state WHERE seed_name = 'group-demo-v1' FOR UPDATE;
    IF inserted_at IS NOT NULL THEN
        COMMIT;
        LEAVE seed;
    END IF;

    SET now_utc = UTC_TIMESTAMP(3);
    SET today_kst = DATE(now_utc + INTERVAL 9 HOUR);

    INSERT INTO group_club (name, region, venue, schedule_label, description, owner)
    VALUES ('[데모] 한강 랠리', '서울 동작구', '데모 흑석체육관', '화·토 저녁',
            '초보자도 함께하는 복식 동호회입니다. 일정, 게시판, 회비 장부를 확인할 수 있습니다.', 'demo:host');
    SET han_river = LAST_INSERT_ID();

    INSERT INTO group_club (name, region, venue, schedule_label, description, owner)
    VALUES ('[데모] 남산 배드민턴', '서울 용산구', '데모 남산체육관', '목요일 저녁',
            '정식 회원과 체험 게스트를 각각 모집하는 동호회입니다.', 'demo:host');
    SET nam_san = LAST_INSERT_ID();

    INSERT INTO group_club (name, region, venue, schedule_label, description, owner)
    VALUES ('[데모] 강남 아침 셔틀', '서울 강남구', '데모 양재체육관', '일요일 오전',
            '아침에 가볍게 운동하고 싶은 배드민턴 동호회입니다.', 'demo:guest');
    SET morning_club = LAST_INSERT_ID();

    INSERT INTO group_club_profile (club_id, weekday_mask, activity_period, monthly_fee, join_terms)
    VALUES
        (han_river, 34, 'EVENING', 25000, '초보자 가입 가능. 실내 운동화와 개인 라켓을 준비해 주세요.'),
        (nam_san, 8, 'EVENING', 30000, '복식 기본 규칙을 아는 분을 환영합니다. 게스트 체험 가능.'),
        (morning_club, 64, 'MORNING', 0, '참가비는 일정별로 확인해 주세요.');

    INSERT INTO group_club_member (club_id, actor, status)
    VALUES
        (han_river, 'demo:guest', 'MEMBER'),
        (han_river, 'demo:서윤', 'MEMBER'),
        (han_river, 'demo:도현', 'PENDING'),
        (morning_club, 'demo:지민', 'MEMBER');

    INSERT INTO group_club_member (club_id, actor, status) VALUES (nam_san, 'demo:guest', 'PENDING');
    SET membership_request = LAST_INSERT_ID();

    INSERT INTO group_club_notice (club_id, title, body) VALUES
        (han_river, '6번 코트에서 모입니다', '시작 10분 전에 코트 옆에 모입니다. 공용 셔틀콕은 운영진이 준비합니다.'),
        (han_river, '이번 달 회비 안내', '회비·정산 메뉴에서 개인 납부 상태와 납부기한을 확인해 주세요.'),
        (nam_san, '첫 방문 안내', '게스트 승인 후 1층 안내데스크에서 체육관 이용 방법을 확인해 주세요.');

    INSERT INTO group_club_event (club_id, title, starts_at_utc, venue)
    VALUES (han_river, '지난 토요 친선 복식', now_utc - INTERVAL 3 DAY, '데모 흑석체육관');
    SET past_event = LAST_INSERT_ID();
    INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee, cancelled)
    VALUES (past_event, 'REGULAR', now_utc - INTERVAL 4 DAY, 8, 4000, FALSE);

    WHILE occurrence < 3 DO
        SET event_start = DATE_ADD(now_utc + INTERVAL 6 HOUR, INTERVAL (occurrence * 7) DAY);
        INSERT INTO group_club_event (club_id, title, starts_at_utc, venue)
        VALUES (han_river, CONCAT('정기 복식 연습 ', occurrence + 1, '회차'), event_start, '데모 흑석체육관');
        IF occurrence = 0 THEN
            SET next_event = LAST_INSERT_ID();
        END IF;
        INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee, cancelled)
        VALUES (LAST_INSERT_ID(), 'REGULAR', event_start - INTERVAL 2 HOUR, 12, 4000, FALSE);
        SET occurrence = occurrence + 1;
    END WHILE;

    INSERT INTO group_club_event (club_id, title, starts_at_utc, venue)
    VALUES (nam_san, '게스트 체험 복식', now_utc + INTERVAL 6 DAY, '데모 남산체육관');
    SET guest_event = LAST_INSERT_ID();
    INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee, cancelled)
    VALUES (guest_event, 'CASUAL', now_utc + INTERVAL 5 DAY, 6, 6000, FALSE);

    INSERT INTO group_club_event (club_id, title, starts_at_utc, venue)
    VALUES (han_river, '우천으로 취소된 야외 번개', now_utc - INTERVAL 10 DAY, '데모 한강 코트');
    SET cancelled_event = LAST_INSERT_ID();
    INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee, cancelled)
    VALUES (cancelled_event, 'CASUAL', now_utc - INTERVAL 11 DAY, 8, 0, TRUE);

    INSERT INTO group_club_attendance (event_id, actor) VALUES
        (past_event, 'demo:host'), (past_event, 'demo:guest'), (past_event, 'demo:서윤'),
        (next_event, 'demo:host'), (next_event, 'demo:guest'), (guest_event, 'demo:host');
    INSERT INTO group_event_checkin (event_id, actor, attendance) VALUES
        (past_event, 'demo:host', 'PRESENT'), (past_event, 'demo:guest', 'PRESENT'), (past_event, 'demo:서윤', 'ABSENT');

    INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, capacity, description)
    VALUES ('[데모] 남산 동호회원 모집', 'MEMBER', now_utc + INTERVAL 14 DAY, '데모 남산체육관', 5,
            '목요일 저녁에 꾸준히 운동할 신규 회원을 모집합니다.');
    SET member_post = LAST_INSERT_ID();

    INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, capacity, description)
    VALUES ('[데모] 남산 게스트 모집', 'GUEST', now_utc + INTERVAL 6 DAY, '데모 남산체육관', 2,
            '체험 복식 일정에 함께할 외부 게스트를 모집합니다.');
    SET guest_post = LAST_INSERT_ID();

    INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, capacity, description)
    VALUES ('[데모] 한강 복식 파트너 모집', 'PARTNER', now_utc + INTERVAL 3 DAY, '데모 흑석체육관', 2,
            '수비와 로테이션을 함께 연습할 파트너를 찾습니다.');
    SET partner_post = LAST_INSERT_ID();

    INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, capacity, description)
    VALUES ('[데모] 일요일 아침 번개', 'PICKUP', now_utc + INTERVAL 9 DAY, '데모 양재체육관', 6,
            '코트는 확보했습니다. 실내 운동화를 준비해 주세요.');
    SET pickup_post = LAST_INSERT_ID();

    INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, capacity, description)
    VALUES ('[데모] 단식 연습 정원 충족', 'PARTNER', now_utc + INTERVAL 5 DAY, '데모 흑석체육관', 1,
            '이미 참가자 한 명이 확정된 모집 글입니다.');
    SET full_post = LAST_INSERT_ID();

    INSERT INTO group_recruitment_owner (recruitment_id, actor) VALUES
        (member_post, 'demo:host'), (guest_post, 'demo:host'), (partner_post, 'demo:host'),
        (pickup_post, 'demo:guest'), (full_post, 'demo:host');
    INSERT INTO group_club_recruitment (recruitment_id, club_id) VALUES (member_post, nam_san), (guest_post, nam_san);
    INSERT INTO group_recruitment_rules
        (recruitment_id, event_id, deadline_utc, fee, game_format, court_status, minimum_players)
    VALUES
        (member_post, NULL, now_utc + INTERVAL 14 DAY, 0, '', '', NULL),
        (guest_post, guest_event, now_utc + INTERVAL 5 DAY, 6000, '', '', NULL),
        (partner_post, NULL, now_utc + INTERVAL 16 HOUR, 3000, 'DOUBLES', '', NULL),
        (pickup_post, NULL, now_utc + INTERVAL 8 DAY, 5000, '', 'BOOKED', 4),
        (full_post, NULL, now_utc + INTERVAL 4 DAY, 3000, 'SINGLES', '', NULL);
    INSERT INTO group_membership_source (member_id, recruitment_id) VALUES (membership_request, member_post);
    INSERT INTO group_application (recruitment_id, actor, status) VALUES
        (guest_post, 'demo:guest', 'PENDING'),
        (guest_post, 'demo:민준', 'APPROVED'),
        (partner_post, 'demo:guest', 'PENDING'),
        (pickup_post, 'demo:host', 'PENDING'),
        (full_post, 'demo:서윤', 'APPROVED');

    INSERT INTO group_club_post (club_id, actor, category, title, body, created_at)
    VALUES (han_river, 'demo:guest', 'GENERAL', '다음 연습에서 복식 로테이션 같이 해요',
            '전위에서 수비로 전환하는 움직임을 맞춰보고 싶습니다.', now_utc - INTERVAL 1 DAY);
    SET board_post = LAST_INSERT_ID();
    INSERT INTO group_club_comment (post_id, actor, body, created_at)
    VALUES (board_post, 'demo:host', '좋아요. 시작하고 15분 동안 함께 맞춰 봐요.', now_utc - INTERVAL 10 HOUR);
    INSERT INTO group_club_post (club_id, actor, category, title, body, created_at)
    VALUES (han_river, 'demo:host', 'REVIEW', '지난 친선 복식 후기',
            '서로 콜을 맞추니 수비 위치가 안정됐습니다. 다음엔 서브 리턴을 연습할 예정입니다.', now_utc - INTERVAL 2 DAY);

    INSERT INTO group_saved_club (actor, club_id)
    VALUES ('demo:guest', han_river), ('demo:guest', nam_san), ('demo:host', morning_club);
    INSERT INTO group_saved_recruitment (actor, recruitment_id)
    VALUES ('demo:guest', partner_post), ('demo:guest', guest_post), ('demo:host', pickup_post);
    INSERT INTO group_inbox (actor, kind, title, club_id, recruitment_id, created_at, read_at) VALUES
        ('demo:host', 'CLUB', '새 동호회 가입 신청', nam_san, member_post, now_utc - INTERVAL 2 HOUR, NULL),
        ('demo:host', 'RECRUITMENT', '새 참가 신청 · 남산 게스트 모집', nam_san, guest_post, now_utc - INTERVAL 1 HOUR, NULL),
        ('demo:guest', 'CLUB', '새 공지 · 6번 코트에서 모입니다', han_river, NULL, now_utc - INTERVAL 3 HOUR, NULL),
        ('demo:guest', 'FINANCE', '이번 달 회비 청구 안내', han_river, NULL, now_utc - INTERVAL 4 HOUR, NULL),
        ('demo:guest', 'CLUB', '한강 랠리 가입 승인', han_river, NULL, now_utc - INTERVAL 2 DAY, now_utc - INTERVAL 1 DAY);

    INSERT INTO group_fee_batch (club_id, batch_key, title, due_on)
    VALUES (han_river, CONCAT('MONTH:', DATE_FORMAT(today_kst, '%Y-%m')),
            CONCAT(DATE_FORMAT(today_kst, '%Y-%m'), ' 월 회비'), today_kst + INTERVAL 2 DAY);
    SET dues_batch = LAST_INSERT_ID();
    INSERT INTO group_fee_line (batch_id, actor, amount, paid_at)
    VALUES (dues_batch, 'demo:host', 25000, now_utc), (dues_batch, 'demo:guest', 25000, NULL),
           (dues_batch, 'demo:서윤', 25000, NULL);

    INSERT INTO group_fee_batch (club_id, batch_key, event_id, title, due_on)
    VALUES (han_river, CONCAT('EVENT:', past_event), past_event, '모임 비용 분담 · 지난 토요 친선 복식', today_kst + INTERVAL 1 DAY);
    SET split_batch = LAST_INSERT_ID();
    INSERT INTO group_fee_line (batch_id, actor, amount, paid_at)
    VALUES (split_batch, 'demo:host', 3334, now_utc), (split_batch, 'demo:guest', 3333, NULL),
           (split_batch, 'demo:서윤', 3333, now_utc);

    INSERT INTO group_club_ledger (club_id, direction, title, amount, booked_on, request_key) VALUES
        (han_river, 'INCOME', '셔틀콕 지원금', 10000, today_kst, 'de000000000000000000000000000001'),
        (han_river, 'EXPENSE', '코트 대관 및 셔틀콕', 18500, today_kst, 'de000000000000000000000000000002');

    UPDATE group_demo_seed_state SET completed_at = now_utc WHERE seed_name = 'group-demo-v1';
    COMMIT;
END$$
DELIMITER ;

CALL rally_seed_group_demo_v1();

SELECT 'group-demo-v1' AS demo_dataset, completed_at AS first_seeded_at_utc
FROM group_demo_seed_state
WHERE seed_name = 'group-demo-v1';
