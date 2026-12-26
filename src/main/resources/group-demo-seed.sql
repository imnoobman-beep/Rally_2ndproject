-- RALLY 모임 탭 개발용 공통 더미데이터 최초 설치 (MySQL 8.4).
-- group-schema.sql 실행 후 개발 DB에 최초 한 번만 적용한다.
-- 팀 공통 초기 기준 시각(한국 시간). 팀 공유 전에 변경 가능하다.
-- 이미 초기화했거나 이전 더미데이터가 있으면 데이터를 건드리지 않고 종료한다.
-- 이후 추가·수정·삭제한 테스트 데이터는 유지되며, 자동 재생성하지 않는다.
USE rally;
SET @rally_demo_reference_kst = COALESCE(@rally_demo_reference_kst, CAST('2026-12-26 21:00:00' AS DATETIME));

DROP PROCEDURE IF EXISTS rally_seed_group_demo;
DELIMITER $$
CREATE PROCEDURE rally_seed_group_demo(IN reference_kst DATETIME)
SQL SECURITY INVOKER
seed: BEGIN
    DECLARE now_utc DATETIME(3);
    DECLARE today DATE;
    DECLARE wed, sat, tue, next_wed, next_sat, next_tue DATE;
    DECLARE live_start DATETIME(3);
    DECLARE i INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF reference_kst IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A valid shared reference time is required';
    END IF;
    SET today = DATE(reference_kst);
    SET now_utc = reference_kst - INTERVAL 9 HOUR;
    START TRANSACTION;
    -- PK를 사용해 동시에 실행해도 최초 한 번만 데이터를 생성한다.
    INSERT IGNORE INTO group_demo_initialization (seed_key, reference_kst, initialized_at_utc, origin)
    VALUES ('group-demo-v1', reference_kst, UTC_TIMESTAMP(3), 'INITIAL');
    IF ROW_COUNT() = 0 THEN
        COMMIT;
        SELECT 'Demo already initialized; existing data preserved' AS result;
        LEAVE seed;
    END IF;

    -- 구버전에서 이미 설치한 데이터는 건드리지 않고 최초 설치 이력만 등록한다.
    IF EXISTS (SELECT 1 FROM member WHERE id IN (
                'demo_owner', 'demo_staff', 'demo_member', 'demo_multi',
                'demo_noclub', 'demo_apply', 'demo_active', 'demo_new',
                'demo_repeat', 'demo_bucheon', 'demo_bundang', 'demo_busan',
                'demo_13', 'demo_14', 'demo_15', 'demo_16',
                'demo_17', 'demo_18', 'demo_19', 'demo_20',
                'demo_21', 'demo_22', 'demo_23', 'demo_24',
                'demo_25', 'demo_26', 'demo_27', 'demo_28'
            ) AND COALESCE(email, '') <> CONCAT(id, '@rally.test')) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A real account uses a reserved demo ID; seed aborted';
    END IF;
    IF EXISTS (SELECT 1 FROM member WHERE id IN (
                'demo_owner', 'demo_staff', 'demo_member', 'demo_multi',
                'demo_noclub', 'demo_apply', 'demo_active', 'demo_new',
                'demo_repeat', 'demo_bucheon', 'demo_bundang', 'demo_busan',
                'demo_13', 'demo_14', 'demo_15', 'demo_16',
                'demo_17', 'demo_18', 'demo_19', 'demo_20',
                'demo_21', 'demo_22', 'demo_23', 'demo_24',
                'demo_25', 'demo_26', 'demo_27', 'demo_28'
            ) AND email = CONCAT(id, '@rally.test'))
       OR EXISTS (SELECT 1 FROM group_club WHERE name LIKE '[TEST]%' AND owner LIKE 'user:demo\_%')
       OR EXISTS (SELECT 1 FROM match_entry WHERE title LIKE '[TEST]%' AND host_id LIKE 'demo\_%') THEN
        UPDATE group_demo_initialization SET origin = 'LEGACY', reference_kst = NULL
        WHERE seed_key = 'group-demo-v1';
        COMMIT;
        SELECT 'Existing demo data adopted; every existing row preserved' AS result;
        LEAVE seed;
    END IF;

    SET wed = today - INTERVAL (MOD(WEEKDAY(today) - 2 + 6, 7) + 1) DAY;
    SET sat = today - INTERVAL (MOD(WEEKDAY(today) - 5 + 6, 7) + 1) DAY;
    SET tue = today - INTERVAL (MOD(WEEKDAY(today) - 1 + 6, 7) + 1) DAY;
    SET next_wed = wed + INTERVAL IF(wed + INTERVAL 7 DAY = today, 14, 7) DAY;
    SET next_sat = sat + INTERVAL IF(sat + INTERVAL 7 DAY = today, 14, 7) DAY;
    SET next_tue = tue + INTERVAL IF(tue + INTERVAL 7 DAY = today, 14, 7) DAY;
    -- 진행 중인 오늘 모임: 실행 시각 약 1시간 전에 시작
    SET live_start = DATE_FORMAT(now_utc - INTERVAL 70 MINUTE, '%Y-%m-%d %H:00:00');

    -- 1. 준비 표. 연결할 때 쓰는 번호(k)와 실제 ID를 함께 둔다.
    DROP TEMPORARY TABLE IF EXISTS demo_club, demo_event, demo_post, demo_match, demo_video, demo_article,
        demo_session, demo_seg, demo_peer, demo_fee;
    CREATE TEMPORARY TABLE demo_club (k INT PRIMARY KEY, id BIGINT, name VARCHAR(120), region VARCHAR(120),
        venue VARCHAR(120), address VARCHAR(200), lat DOUBLE, lng DOUBLE, schedule VARCHAR(120), about VARCHAR(1000),
        owner VARCHAR(50), weekdays INT, period VARCHAR(16), fee INT, terms VARCHAR(500), closed INT,
        members VARCHAR(600), staff VARCHAR(100)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_event (k INT PRIMARY KEY, id BIGINT, club INT, title VARCHAR(120), starts DATETIME(3),
        ends DATETIME(3), type VARCHAR(20), capacity INT, fee INT, cancelled INT,
        people VARCHAR(600), present VARCHAR(600), absent VARCHAR(600)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_post (k INT PRIMARY KEY, id BIGINT, title VARCHAR(120), type VARCHAR(20), starts DATETIME(3),
        deadline DATETIME(3), place INT, capacity INT, about VARCHAR(1000), club INT, author VARCHAR(50), event INT, fee INT,
        format VARCHAR(24), court VARCHAR(16), minimum INT, lifecycle VARCHAR(16),
        approved VARCHAR(300), pending VARCHAR(300), rejected VARCHAR(300)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_match (k INT PRIMARY KEY, id BIGINT, title VARCHAR(120), event INT, post INT,
        starts DATETIME(3), minutes INT, type VARCHAR(20), place INT, players VARCHAR(300), status VARCHAR(20),
        mine INT, theirs INT, sets VARCHAR(60)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_video (k INT PRIMARY KEY, id BIGINT, member VARCHAR(50), title VARCHAR(120), status VARCHAR(20),
        uploaded DATETIME, matched INT, event INT, subject VARCHAR(50), shared INT, agreed INT) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_article (k INT PRIMARY KEY, id BIGINT, club INT, author VARCHAR(50), category VARCHAR(12),
        title VARCHAR(120), body VARCHAR(3000), written DATETIME(3)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_session (k INT PRIMARY KEY, club INT, starts DATETIME(3), minutes INT,
        people VARCHAR(600)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_seg (session INT, member VARCHAR(50), token CHAR(16) CHARACTER SET ascii COLLATE ascii_bin,
        club_id BIGINT, start_ms BIGINT, end_ms BIGINT, INDEX (session)) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_fee (k INT PRIMARY KEY, id BIGINT, club INT, batch_key VARCHAR(24), event INT,
        title VARCHAR(180), due DATE, amount INT, unpaid VARCHAR(600)) DEFAULT CHARACTER SET utf8mb4;


    -- 2. 테스트 계정 28명
    INSERT INTO member (id, pw, nickname, name, email, address, interests, intro, role, provider,
            local_grade, national_grade, playing_since, join_date)
    SELECT v.id, '1234', v.nickname, v.name, CONCAT(v.id, '@rally.test'), v.address, '배드민턴',
        '[TEST] 모임 탭 테스트 계정', 'USER', 'LOCAL', v.local_grade, v.national_grade, YEAR(today) - v.years, now_utc
    FROM (
        SELECT 'demo_owner' AS id, '한결' AS nickname, '김한결' AS name, '서울 송파구' AS address,
               'B' AS local_grade, 'C' AS national_grade, 9 AS years
        UNION ALL SELECT 'demo_staff', '서준', '이서준', '서울 송파구', 'C', 'D', 6
        UNION ALL SELECT 'demo_member', '하린', '박하린', '서울 송파구', 'D', NULL, 2
        UNION ALL SELECT 'demo_multi', '도윤', '최도윤', '경기 성남시', 'B', 'C', 8
        UNION ALL SELECT 'demo_noclub', '지우', '정지우', '서울 강동구', '초심', NULL, 1
        UNION ALL SELECT 'demo_apply', '시온', '강시온', '서울 송파구', 'D', NULL, 2
        UNION ALL SELECT 'demo_active', '유나', '조유나', '서울 강남구', 'A', 'B', 11
        UNION ALL SELECT 'demo_new', '은호', '윤은호', '서울 송파구', '왕초심', NULL, 0
        UNION ALL SELECT 'demo_repeat', '태오', '장태오', '서울 송파구', 'C', 'D', 5
        UNION ALL SELECT 'demo_bucheon', '민서', '임민서', '경기 부천시', 'C', 'C', 7
        UNION ALL SELECT 'demo_bundang', '재윤', '한재윤', '경기 성남시', 'B', 'B', 12
        UNION ALL SELECT 'demo_busan', '소율', '오소율', '부산 해운대구', 'D', NULL, 3
        UNION ALL SELECT 'demo_13', '예준', '서예준', '서울 송파구', 'C', 'D', 4
        UNION ALL SELECT 'demo_14', '수아', '신수아', '서울 강동구', 'D', NULL, 2
        UNION ALL SELECT 'demo_15', '지호', '권지호', '서울 송파구', '초심', NULL, 1
        UNION ALL SELECT 'demo_16', '다은', '황다은', '서울 광진구', 'D', '초심', 3
        UNION ALL SELECT 'demo_17', '준우', '안준우', '서울 송파구', 'B', NULL, 10
        UNION ALL SELECT 'demo_18', '채원', '송채원', '경기 하남시', 'C', 'D', 5
        UNION ALL SELECT 'demo_19', '건우', '전건우', '서울 강남구', NULL, NULL, NULL
        UNION ALL SELECT 'demo_20', '서아', '홍서아', '서울 송파구', '초심', NULL, 1
        UNION ALL SELECT 'demo_21', '현우', '유현우', '서울 송파구', 'D', NULL, 4
        UNION ALL SELECT 'demo_22', '나윤', '고나윤', '경기 부천시', 'C', NULL, 6
        UNION ALL SELECT 'demo_23', '승민', '문승민', '경기 부천시', 'D', 'D', 3
        UNION ALL SELECT 'demo_24', '가은', '양가은', '인천 부평구', 'B', 'C', 8
        UNION ALL SELECT 'demo_25', '시우', '손시우', '경기 성남시', 'C', NULL, 5
        UNION ALL SELECT 'demo_26', '유진', '배유진', '경기 용인시', '준자강', 'A', 15
        UNION ALL SELECT 'demo_27', '태민', '백태민', '부산 수영구', 'D', NULL, 2
        UNION ALL SELECT 'demo_28', '아린', '허아린', '부산 해운대구', NULL, NULL, 1
    ) v
    WHERE NOT EXISTS (SELECT 1 FROM member m WHERE m.id = v.id);

    -- 3. 규모·지역이 다른 동호회 5개 (마지막은 운영 종료)
    INSERT INTO demo_club VALUES
        (1, NULL, '[TEST] 송파 스매시 클럽', '서울 송파구', '송파 랠리체육관', '서울 송파구 테스트로 10', 37.5012, 127.1220,
         '수요일 저녁 7시 30분', '복식 위주로 꾸준히 운동하는 테스트 동호회입니다.', 'demo_owner', 4, 'EVENING', 35000,
         '월 2회 이상 참석할 수 있는 분', 0,
         'demo_staff,demo_member,demo_multi,demo_active,demo_new,demo_repeat,demo_13,demo_14,demo_15,demo_16,demo_17,demo_18,demo_19,demo_20,demo_21',
         'demo_staff'),
        (2, NULL, '[TEST] 부천 셔틀메이트', '경기 부천시', '부천 셔틀아레나', '경기 부천시 테스트로 20', 37.5035, 126.7660,
         '토요일 오전 9시', '주말 오전에 모이는 중간 규모 테스트 동호회입니다.', 'demo_bucheon', 32, 'MORNING', 20000,
         '', 0, 'demo_multi,demo_active,demo_22,demo_23,demo_24,demo_25', 'demo_24'),
        (3, NULL, '[TEST] 분당 새벽민턴', '경기 성남시', '분당 아침체육관', '경기 성남시 분당구 테스트로 30', 37.3780, 127.1150,
         '화요일 오전 6시 30분', '출근 전 단식 위주로 운동합니다.', 'demo_bundang', 2, 'MORNING', 0,
         '지역 C급 이상', 0, 'demo_multi,demo_25,demo_26,demo_13', ''),
        (4, NULL, '[TEST] 해운대 주말클럽', '부산 해운대구', '해운대 민턴홀', '부산 해운대구 테스트로 40', 35.1631, 129.1636,
         '일요일 오후 2시', '이제 막 시작한 소규모 테스트 동호회입니다.', 'demo_busan', 64, 'AFTERNOON', NULL,
         '', 0, 'demo_27,demo_28', ''),
        (5, NULL, '[TEST] 인천 콕콕 (운영 종료)', '인천 부평구', '부평 콕체육관', '인천 부평구 테스트로 50', 37.5070, 126.7218,
         '금요일 저녁 8시', '운영 종료 화면 확인용입니다.', 'demo_13', 16, 'EVENING', 10000,
         '', 1, 'demo_14,demo_22', '');
    SET i = 1;
    WHILE i <= 5 DO
        INSERT INTO group_club (name, region, venue, venue_info, schedule_label, description, owner, closed_at)
        SELECT name, region, venue, JSON_OBJECT('placeId', '', 'name', venue, 'address', address, 'venueType', '체육관',
                'latitude', lat, 'longitude', lng), schedule, about, CONCAT('user:', owner),
            IF(closed, now_utc - INTERVAL 10 DAY, NULL) FROM demo_club WHERE k = i;
        UPDATE demo_club SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO group_club_profile (club_id, weekday_mask, activity_period, monthly_fee, join_terms)
        SELECT id, weekdays, period, fee, terms FROM demo_club;
    INSERT INTO group_club_member (club_id, actor, status, staff)
        SELECT c.id, CONCAT('user:', m.id), 'MEMBER', FIND_IN_SET(m.id, c.staff) > 0
        FROM demo_club c JOIN member m ON FIND_IN_SET(m.id, c.members);
    INSERT INTO group_club_member (club_id, actor, status, message)
        SELECT c.id, v.actor, v.status, v.message FROM demo_club c JOIN (
            SELECT 1 AS club, 'user:demo_apply' AS actor, 'PENDING' AS status, '수요일마다 참석할 수 있습니다. 잘 부탁드려요.' AS message
            UNION ALL SELECT 1, 'user:demo_22', 'PENDING', '부천에서 이사 와서 새 동호회를 찾고 있습니다.'
            UNION ALL SELECT 1, 'user:demo_28', 'REJECTED', NULL
            UNION ALL SELECT 1, 'user:demo_27', 'CANCELLED', NULL
            UNION ALL SELECT 2, 'user:demo_28', 'PENDING', NULL) v ON v.club = c.k;

    -- 4. 일정: 지난 일정, 진행 중, 예정, 취소, 정원 마감과 대기
    INSERT INTO demo_event VALUES
        (1, NULL, 1, '수요 정기운동', TIMESTAMP(wed, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_staff,demo_member,demo_active,demo_repeat,demo_13,demo_14,demo_16,demo_18,demo_21',
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_18', 'demo_21'),
        (2, NULL, 1, '수요 정기운동', TIMESTAMP(wed - INTERVAL 7 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_multi,demo_13,demo_15,demo_17',
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_multi,demo_13,demo_17', 'demo_15'),
        (3, NULL, 1, '수요 정기운동', TIMESTAMP(wed - INTERVAL 14 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_staff,demo_member,demo_active,demo_repeat,demo_13,demo_17,demo_20',
         'demo_owner,demo_staff,demo_member,demo_active,demo_repeat,demo_13,demo_17,demo_20', ''),
        (4, NULL, 1, '수요 정기운동', TIMESTAMP(wed - INTERVAL 21 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_active,demo_repeat,demo_13,demo_14,demo_18',
         'demo_owner,demo_active,demo_repeat,demo_13,demo_14', 'demo_18'),
        (5, NULL, 1, '수요 정기운동', TIMESTAMP(wed - INTERVAL 28 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_17', 'demo_owner,demo_staff,demo_active,demo_repeat,demo_17', ''),
        (6, NULL, 1, '수요 정기운동', TIMESTAMP(wed - INTERVAL 35 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_active,demo_repeat,demo_owner,demo_21', '', ''),
        (7, NULL, 1, '오늘 번개 운동', live_start, live_start + INTERVAL 4 HOUR, 'CASUAL', 12, 0, 0,
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_member,demo_multi', '', ''),
        (8, NULL, 1, '수요 정기운동', TIMESTAMP(next_wed, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_member,demo_new,demo_13,demo_18', '', ''),
        (9, NULL, 1, '수요 정기운동', TIMESTAMP(next_wed + INTERVAL 7 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 0,
         'demo_owner,demo_active', '', ''),
        (10, NULL, 1, '송파 클럽 자체 대회', TIMESTAMP(next_sat + INTERVAL 14 DAY, '01:00'), NULL, 'TOURNAMENT', 32, 15000, 0,
         'demo_owner,demo_staff,demo_active,demo_repeat,demo_17', '', ''),
        (11, NULL, 1, '수요 정기운동 (체육관 공사)', TIMESTAMP(next_wed + INTERVAL 14 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 1, '', '', ''),
        (12, NULL, 1, '수요 정기운동 (휴관)', TIMESTAMP(wed - INTERVAL 42 DAY, '10:30'), NULL, 'REGULAR', 20, 5000, 1, '', '', ''),
        (13, NULL, 1, '단식 집중 연습', TIMESTAMP(today + INTERVAL 3 DAY, '11:00'), NULL, 'CASUAL', 4, 3000, 0,
         'demo_active,demo_repeat,demo_17,demo_owner', '', ''),
        (14, NULL, 2, '토요 정기모임', TIMESTAMP(sat, '00:00'), NULL, 'REGULAR', 16, 0, 0,
         'demo_bucheon,demo_multi,demo_active,demo_22,demo_23', 'demo_bucheon,demo_multi,demo_active,demo_22', 'demo_23'),
        (15, NULL, 2, '토요 정기모임', TIMESTAMP(sat - INTERVAL 7 DAY, '00:00'), NULL, 'REGULAR', 16, 0, 0,
         'demo_bucheon,demo_multi,demo_active,demo_24', 'demo_bucheon,demo_multi,demo_active,demo_24', ''),
        (16, NULL, 2, '토요 정기모임', TIMESTAMP(sat - INTERVAL 14 DAY, '00:00'), NULL, 'REGULAR', 16, 0, 0,
         'demo_bucheon,demo_multi,demo_22,demo_25', 'demo_bucheon,demo_multi,demo_25', 'demo_22'),
        (17, NULL, 2, '토요 정기모임', TIMESTAMP(next_sat, '00:00'), NULL, 'REGULAR', 16, 0, 0,
         'demo_bucheon,demo_multi,demo_active,demo_22', '', ''),
        (18, NULL, 3, '화요 새벽 단식', TIMESTAMP(tue, '00:00') - INTERVAL 150 MINUTE, NULL, 'REGULAR', 8, 0, 0,
         'demo_bundang,demo_multi,demo_26', 'demo_bundang,demo_multi,demo_26', ''),
        (19, NULL, 3, '화요 새벽 단식', TIMESTAMP(tue - INTERVAL 7 DAY, '00:00') - INTERVAL 150 MINUTE, NULL, 'REGULAR', 8, 0, 0,
         'demo_bundang,demo_multi,demo_25', 'demo_bundang,demo_multi', ''),
        (20, NULL, 3, '화요 새벽 단식', TIMESTAMP(next_tue, '00:00') - INTERVAL 150 MINUTE, NULL, 'REGULAR', 8, 0, 0,
         'demo_bundang,demo_multi', '', ''),
        (21, NULL, 4, '첫 모임', TIMESTAMP(next_sat + INTERVAL 1 DAY, '05:00'), NULL, 'REGULAR', 8, 0, 0, 'demo_busan,demo_27', '', ''),
        (22, NULL, 5, '마지막 정기모임', TIMESTAMP(today - INTERVAL 20 DAY, '11:00'), NULL, 'REGULAR', 10, 0, 0,
         'demo_13,demo_14,demo_22', 'demo_13,demo_14', 'demo_22');
    UPDATE demo_event SET ends = starts + INTERVAL IF(club = 3, 90, 120) MINUTE WHERE k > 0 AND ends IS NULL;
    SET i = 1;
    WHILE i <= 22 DO
        INSERT INTO group_club_event (club_id, title, starts_at_utc, ends_at_utc, venue, venue_info)
        SELECT c.id, e.title, e.starts, e.ends, c.venue, g.venue_info
        FROM demo_event e JOIN demo_club c ON c.k = e.club JOIN group_club g ON g.id = c.id WHERE e.k = i;
        UPDATE demo_event SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee, cancelled)
        SELECT id, type, starts - INTERVAL 2 HOUR, capacity, fee, cancelled FROM demo_event;
    INSERT INTO group_club_attendance (event_id, actor)
        SELECT e.id, CONCAT('user:', m.id) FROM demo_event e JOIN member m ON FIND_IN_SET(m.id, e.people);
    INSERT INTO group_event_checkin (event_id, actor, attendance)
        SELECT e.id, CONCAT('user:', m.id), IF(FIND_IN_SET(m.id, e.present), 'PRESENT', 'ABSENT')
        FROM demo_event e JOIN member m ON FIND_IN_SET(m.id, e.present) OR FIND_IN_SET(m.id, e.absent);
    INSERT INTO group_event_waitlist (event_id, actor, created_at)
        SELECT id, 'user:demo_member', now_utc - INTERVAL 2 HOUR FROM demo_event WHERE k = 13;
    INSERT INTO group_event_waitlist (event_id, actor, created_at)
        SELECT id, 'user:demo_13', now_utc - INTERVAL 1 HOUR FROM demo_event WHERE k = 13;

    -- 5. 회원·게스트·단식·복식·번개 모집
    INSERT INTO demo_post VALUES
        (1, NULL, '[TEST] 송파 스매시 신입 회원 모집', 'MEMBER', now_utc + INTERVAL 30 DAY, now_utc + INTERVAL 25 DAY, 1, 5,
         '수요일 저녁에 함께할 회원을 찾습니다.', 1, 'demo_owner', NULL, 0, '', '', NULL, 'ACTIVE', '', '', ''),
        (2, NULL, '[TEST] 해운대 창단 회원 모집', 'MEMBER', now_utc + INTERVAL 20 DAY, now_utc + INTERVAL 15 DAY, 4, 10,
         '초심자도 환영합니다.', 4, 'demo_busan', NULL, 0, '', '', NULL, 'ACTIVE', '', '', ''),
        (3, NULL, '[TEST] 수요 정기운동 게스트', 'GUEST', NULL, NULL, 1, 3,
         '게스트비는 현장에서 확인해 주세요.', 1, 'demo_owner', 8, 5000, '', '', NULL, 'ACTIVE', 'demo_25', 'demo_26', ''),
        (4, NULL, '[TEST] 단식 파트너 구해요', 'PARTNER', TIMESTAMP(today + INTERVAL 5 DAY, '10:00'), NULL, 1, 1,
         '지역 B~C급 단식 상대를 찾습니다.', NULL, 'demo_active', NULL, 0, 'SINGLES', '', NULL, 'ACTIVE', '', 'demo_apply,demo_17', ''),
        (5, NULL, '[TEST] 복식 한 팀 함께해요', 'PARTNER', TIMESTAMP(today + INTERVAL 6 DAY, '10:00'), NULL, 1, 3,
         '가볍게 복식 두 시간 하실 분', NULL, 'demo_repeat', NULL, 5000, 'DOUBLES', '', NULL, 'ACTIVE', 'demo_18', 'demo_noclub', ''),
        (6, NULL, '[TEST] 주말 혼합복식 파트너', 'PARTNER', TIMESTAMP(next_sat, '05:00'), NULL, 2, 1,
         '부천에서 혼합복식 하실 분', NULL, 'demo_24', NULL, 0, 'MIXED_DOUBLES', '', NULL, 'ACTIVE', '', '', ''),
        (7, NULL, '[TEST] 내일 저녁 번개', 'PICKUP', TIMESTAMP(today + INTERVAL 1 DAY, '11:00'), NULL, 1, 8,
         '코트 두 면 예약했습니다.', NULL, 'demo_noclub', NULL, 7000, '', 'BOOKED', 4, 'ACTIVE', 'demo_14,demo_20,demo_apply', 'demo_15', ''),
        (8, NULL, '[TEST] 이번 주 단식 번개', 'PICKUP', TIMESTAMP(today + INTERVAL 4 DAY, '11:00'), NULL, 3, 4,
         '코트는 인원이 모이면 예약합니다.', NULL, 'demo_multi', NULL, 0, '', 'UNCONFIRMED', 2, 'ACTIVE', '', '', ''),
        (9, NULL, '[TEST] 지난 단식 파트너', 'PARTNER', TIMESTAMP(wed - INTERVAL 5 DAY, '10:00'), NULL, 1, 1,
         '', NULL, 'demo_active', NULL, 0, 'SINGLES', '', NULL, 'ACTIVE', 'demo_repeat', '', 'demo_20'),
        (10, NULL, '[TEST] 지난 복식 파트너', 'PARTNER', TIMESTAMP(wed - INTERVAL 10 DAY, '05:00'), NULL, 2, 3,
         '', NULL, 'demo_multi', NULL, 0, 'DOUBLES', '', NULL, 'ACTIVE', 'demo_active,demo_22,demo_23', '', ''),
        (11, NULL, '[TEST] 취소한 복식 모집', 'PARTNER', TIMESTAMP(today + INTERVAL 2 DAY, '10:00'), NULL, 1, 3,
         '', NULL, 'demo_17', NULL, 0, 'DOUBLES', '', NULL, 'CANCELLED', '', '', ''),
        (12, NULL, '[TEST] 확정된 단식 파트너', 'PARTNER', TIMESTAMP(today + INTERVAL 7 DAY, '10:00'), NULL, 2, 1,
         '', NULL, 'demo_23', NULL, 0, 'SINGLES', '', NULL, 'ACTIVE', 'demo_22', '', '');
    UPDATE demo_post p JOIN demo_event e ON e.k = p.event SET p.starts = e.starts, p.deadline = e.starts - INTERVAL 2 HOUR WHERE p.k = 3;
    UPDATE demo_post SET deadline = starts - INTERVAL 1 HOUR WHERE k > 0 AND deadline IS NULL;
    SET i = 1;
    WHILE i <= 12 DO
        INSERT INTO group_recruitment (title, recruitment_type, starts_at_utc, location_name, venue_info, capacity, description)
        SELECT p.title, p.type, p.starts, c.venue, g.venue_info, p.capacity, p.about
        FROM demo_post p JOIN demo_club c ON c.k = p.place JOIN group_club g ON g.id = c.id WHERE p.k = i;
        UPDATE demo_post SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO group_recruitment_owner (recruitment_id, actor) SELECT id, CONCAT('user:', author) FROM demo_post;
    INSERT INTO group_club_recruitment (recruitment_id, club_id)
        SELECT p.id, c.id FROM demo_post p JOIN demo_club c ON c.k = p.club;
    INSERT INTO group_recruitment_rules (recruitment_id, event_id, deadline_utc, fee, game_format, court_status, minimum_players, lifecycle)
        SELECT p.id, e.id, p.deadline, p.fee, p.format, p.court, p.minimum, p.lifecycle
        FROM demo_post p LEFT JOIN demo_event e ON e.k = p.event;
    INSERT INTO group_application (recruitment_id, actor, status, message)
        SELECT p.id, CONCAT('user:', m.id), CASE WHEN FIND_IN_SET(m.id, p.approved) THEN 'APPROVED'
            WHEN FIND_IN_SET(m.id, p.pending) THEN 'PENDING' ELSE 'REJECTED' END,
            IF(FIND_IN_SET(m.id, p.pending), '함께 운동하고 싶습니다.', NULL)
        FROM demo_post p JOIN member m ON FIND_IN_SET(m.id, CONCAT_WS(',', p.approved, p.pending, p.rejected));
    INSERT INTO group_membership_source (member_id, recruitment_id)
        SELECT m.id, p.id FROM demo_post p JOIN demo_club c ON c.k = 1
        JOIN group_club_member m ON m.club_id = c.id AND m.actor = 'user:demo_apply' WHERE p.k = 1;
    INSERT INTO group_recruitment_talk (recruitment_id, actor, body, created_at)
        SELECT p.id, v.actor, v.body, p.starts - INTERVAL v.hours HOUR FROM demo_post p JOIN (
            SELECT 9 AS post, 'user:demo_active' AS actor, '체육관 1번 코트에서 만나요.' AS body, 5 AS hours
            UNION ALL SELECT 9, 'user:demo_repeat', '네, 10분 전에 도착하겠습니다.', 4
            UNION ALL SELECT 5, 'user:demo_repeat', '라켓은 각자 가져와 주세요.', 100) v ON v.post = p.k;

    -- 6. 경기: 모임에 연결된 경기, 연결 가능한 경기, 모임과 무관한 경기, 점수 미등록, 예정
    INSERT INTO demo_match VALUES
        (1, NULL, '[TEST] 수요 복식 1경기', 1, NULL, TIMESTAMP(wed, '10:40'), 40, '복식', 1, 'demo_active,demo_repeat,demo_owner,demo_staff', 'COMPLETED', 2, 1, '21:17,18:21,21:15'),
        (2, NULL, '[TEST] 수요 단식', 1, NULL, TIMESTAMP(wed, '11:30'), 30, '단식', 1, 'demo_active,demo_repeat', 'COMPLETED', 2, 0, '21:14,21:16'),
        (3, NULL, '[TEST] 단식 리턴매치', 2, NULL, TIMESTAMP(wed - INTERVAL 7 DAY, '10:50'), 30, '단식', 1, 'demo_repeat,demo_active', 'COMPLETED', 0, 2, '15:21,19:21'),
        (4, NULL, '[TEST] 혼합 복식 연습', 2, NULL, TIMESTAMP(wed - INTERVAL 7 DAY, '11:40'), 40, '복식', 1, 'demo_multi,demo_13,demo_active,demo_17', 'COMPLETED', 1, 2, '21:18,17:21,19:21'),
        (5, NULL, '[TEST] 단식 승부', 3, NULL, TIMESTAMP(wed - INTERVAL 14 DAY, '10:40'), 40, '단식', 1, 'demo_active,demo_repeat', 'COMPLETED', 1, 2, '21:19,16:21,18:21'),
        (6, NULL, '[TEST] 신입 환영 복식', 3, NULL, TIMESTAMP(wed - INTERVAL 14 DAY, '11:30'), 40, '복식', 1, 'demo_owner,demo_member,demo_active,demo_repeat', 'COMPLETED', 2, 0, '21:12,21:18'),
        (7, NULL, '[TEST] 점수 미등록 복식', 4, NULL, TIMESTAMP(wed - INTERVAL 21 DAY, '10:50'), 40, '복식', 1, 'demo_owner,demo_active,demo_13,demo_14', 'SCHEDULED', 0, 0, ''),
        (8, NULL, '[TEST] 토요 복식', 14, NULL, TIMESTAMP(sat, '00:20'), 40, '복식', 2, 'demo_multi,demo_active,demo_bucheon,demo_22', 'COMPLETED', 2, 1, '21:19,18:21,21:17'),
        (9, NULL, '[TEST] 토요 단식', 15, NULL, TIMESTAMP(sat - INTERVAL 7 DAY, '00:30'), 30, '단식', 2, 'demo_multi,demo_active', 'COMPLETED', 0, 2, '17:21,16:21'),
        (10, NULL, '[TEST] 새벽 단식', 18, NULL, TIMESTAMP(tue, '00:00') - INTERVAL 140 MINUTE, 40, '단식', 3, 'demo_bundang,demo_multi', 'COMPLETED', 2, 1, '21:17,19:21,21:19'),
        (11, NULL, '[TEST] 평일 개인 연습 경기', NULL, NULL, TIMESTAMP(wed - INTERVAL 2 DAY, '06:10'), 40, '단식', 1, 'demo_active,demo_repeat', 'COMPLETED', 2, 0, '21:18,21:13'),
        (12, NULL, '[TEST] 연결 전 단식 경기', NULL, NULL, TIMESTAMP(wed, '12:05'), 20, '단식', 1, 'demo_active,demo_owner', 'COMPLETED', 1, 0, '21:19'),
        (13, NULL, '[TEST] 다음 수요일 복식', 8, NULL, TIMESTAMP(next_wed, '10:40'), 40, '복식', 1, 'demo_active,demo_repeat,demo_owner,demo_new', 'SCHEDULED', 0, 0, ''),
        (14, NULL, '[TEST] 파트너 단식', NULL, 9, TIMESTAMP(wed - INTERVAL 5 DAY, '10:10'), 40, '단식', 1, 'demo_active,demo_repeat', 'COMPLETED', 2, 1, '21:19,18:21,21:16'),
        (15, NULL, '[TEST] 파트너 복식', NULL, 10, TIMESTAMP(wed - INTERVAL 10 DAY, '05:10'), 40, '복식', 2, 'demo_multi,demo_active,demo_22,demo_23', 'COMPLETED', 2, 0, '21:15,21:18');
    SET i = 1;
    WHILE i <= 15 DO
        INSERT INTO match_entry (title, match_date, end_time, match_type, location_name, location_address, latitude, longitude,
                status, my_score, opponent_score, host_id, venue_type, set_scores, score_version)
        SELECT m.title, CONCAT(DATE_FORMAT(m.starts + INTERVAL 9 HOUR, '%Y-%m-%d %H:%i'), ' ~ ',
                DATE_FORMAT(m.starts + INTERVAL 540 + m.minutes MINUTE, '%H:%i')),
            DATE_FORMAT(m.starts + INTERVAL 540 + m.minutes MINUTE, '%H:%i'), m.type, c.venue, c.address, c.lat, c.lng,
            m.status, m.mine, m.theirs, SUBSTRING_INDEX(m.players, ',', 1), '체육관', m.sets, IF(m.sets = '', 0, 1)
        FROM demo_match m JOIN demo_club c ON c.k = m.place WHERE m.k = i;
        UPDATE demo_match SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO match_participant (match_id, member_id, status)
        SELECT d.id, m.id, 'JOINED' FROM demo_match d JOIN member m ON FIND_IN_SET(m.id, d.players);
    INSERT INTO group_match_link (match_id, event_id, recruitment_id, actor, created_here, created_at)
        SELECT m.id, e.id, p.id, CONCAT('user:', SUBSTRING_INDEX(m.players, ',', 1)), TRUE, m.starts
        FROM demo_match m LEFT JOIN demo_event e ON e.k = m.event LEFT JOIN demo_post p ON p.k = m.post
        WHERE m.event IS NOT NULL OR m.post IS NOT NULL;
    INSERT INTO match_journal (match_id, member_id, kind, rating, content)
        SELECT id, 'demo_active', 'ACTIVITY', NULL, '전위 플레이가 잘 맞았습니다.' FROM demo_match WHERE k = 1;
    INSERT INTO match_journal (match_id, member_id, kind, rating, content)
        SELECT id, 'demo_active', 'SELF', 4, '백핸드 클리어를 더 연습하기' FROM demo_match WHERE k = 2;
    INSERT INTO venue_review (match_id, member_id, location_name, location_address, venue_type, rating, content)
        SELECT m.id, 'demo_active', c.venue, c.address, '체육관', 5, '[TEST] 코트 바닥이 미끄럽지 않아 좋습니다.'
        FROM demo_match m JOIN demo_club c ON c.k = 1 WHERE m.k = 11;
    INSERT INTO group_venue_review (event_id, actor, rating, content, created_at)
        SELECT id, 'user:demo_owner', 4, '[TEST] 조명이 밝고 주차가 편합니다.', ends FROM demo_event WHERE k = 2;
    INSERT INTO group_venue_review (event_id, actor, rating, content, created_at)
        SELECT id, 'user:demo_bucheon', 3, '[TEST] 오전에는 조금 춥습니다.', ends FROM demo_event WHERE k = 14;

    -- 7. 영상 분석 기록. 실제 영상·결과 파일은 없으므로 결과 화면은 '저장된 분석 결과 없음'으로 나온다.
    INSERT INTO demo_video VALUES
        (1, NULL, 'demo_active', '[TEST] 수요 복식 분석', 'COMPLETED', TIMESTAMP(wed, '22:30'), 1, NULL, 'demo_active', 1, 0),
        (2, NULL, 'demo_active', '[TEST] 태오 단식 폼 분석', 'COMPLETED', TIMESTAMP(wed - INTERVAL 7 DAY, '23:00'), NULL, 2, 'demo_repeat', 1, 1),
        (3, NULL, 'demo_active', '[TEST] 동의 대기 중인 분석', 'COMPLETED', TIMESTAMP(wed - INTERVAL 13 DAY, '09:00'), NULL, 3, 'demo_owner', 1, 0),
        (4, NULL, 'demo_repeat', '[TEST] 연결 전 수요 단식 영상', 'COMPLETED', TIMESTAMP(wed, '23:10'), NULL, NULL, NULL, 0, 0),
        (5, NULL, 'demo_active', '[TEST] 늦게 올린 개인 연습 영상', 'COMPLETED', TIMESTAMP(wed - INTERVAL 1 DAY, '08:00'), NULL, NULL, NULL, 0, 0),
        (6, NULL, 'demo_member', '[TEST] 분석에 실패한 영상', 'FAILED', TIMESTAMP(wed, '23:20'), NULL, NULL, NULL, 0, 0),
        (7, NULL, 'demo_multi', '[TEST] 새벽 단식 분석', 'COMPLETED', TIMESTAMP(tue, '09:00'), 10, NULL, 'demo_multi', 0, 0);
    SET i = 1;
    WHILE i <= 7 DO
        INSERT INTO analysis_job (member_id, title, original_name, video_path, status, created_at, completed_at)
        SELECT member, title, CONCAT('demo-', k, '.mp4'), CONCAT('demo/00000000-0000-4000-8000-0000000d00', LPAD(k, 2, '0'), '.mp4'),
            status, uploaded, IF(status = 'COMPLETED', uploaded + INTERVAL 5 MINUTE, NULL) FROM demo_video WHERE k = i;
        UPDATE demo_video SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO group_analysis_link (analysis_id, match_id, event_id, actor, subject, shared, subject_agreed, created_at)
        SELECT v.id, m.id, e.id, CONCAT('user:', v.member), CONCAT('user:', v.subject), v.shared, v.agreed, v.uploaded - INTERVAL 9 HOUR
        FROM demo_video v LEFT JOIN demo_match m ON m.k = v.matched LEFT JOIN demo_event e ON e.k = v.event
        WHERE v.matched IS NOT NULL OR v.event IS NOT NULL;

    -- 8. 근접 활동 기록. 앱과 같은 형식의 참여 시간(최대 2시간)과 양쪽 관측을 만들고, 겹친 시간만 공동 활동으로 저장한다.
    INSERT INTO demo_session VALUES
        (1, 1, TIMESTAMP(wed, '10:35'), 100, 'demo_active,demo_repeat,demo_owner,demo_staff,demo_member'),
        (2, 1, TIMESTAMP(wed - INTERVAL 7 DAY, '10:35'), 100, 'demo_active,demo_repeat,demo_owner,demo_multi,demo_17'),
        (3, 1, TIMESTAMP(wed - INTERVAL 14 DAY, '10:35'), 100, 'demo_active,demo_repeat,demo_owner,demo_member'),
        (4, 1, TIMESTAMP(wed - INTERVAL 21 DAY, '10:35'), 90, 'demo_active,demo_repeat,demo_owner,demo_13'),
        (5, 1, TIMESTAMP(wed - INTERVAL 28 DAY, '10:35'), 95, 'demo_active,demo_repeat,demo_staff'),
        (6, 1, TIMESTAMP(wed - INTERVAL 35 DAY, '10:40'), 80, 'demo_active,demo_repeat'),
        -- 일정 없이 함께 운동한 기록: 7은 경기가 있고 8은 연결할 경기와 영상이 없다.
        (7, 1, TIMESTAMP(wed - INTERVAL 2 DAY, '06:00'), 70, 'demo_active,demo_repeat'),
        (8, 1, TIMESTAMP(wed - INTERVAL 9 DAY, '06:00'), 45, 'demo_owner,demo_17'),
        -- 오늘 진행 중인 일정의 기록
        (9, 1, live_start + INTERVAL 5 MINUTE, 40, 'demo_active,demo_repeat,demo_owner'),
        (10, 2, TIMESTAMP(sat, '00:05'), 100, 'demo_multi,demo_active,demo_bucheon,demo_22'),
        (11, 2, TIMESTAMP(sat - INTERVAL 7 DAY, '00:05'), 100, 'demo_multi,demo_active,demo_24'),
        (12, 3, TIMESTAMP(tue, '00:00') - INTERVAL 145 MINUTE, 80, 'demo_bundang,demo_multi,demo_26');
    INSERT INTO demo_seg (session, member, club_id, start_ms, end_ms)
        SELECT s.k, m.id, c.id, TIMESTAMPDIFF(SECOND, '1970-01-01', s.starts) * 1000,
            (TIMESTAMPDIFF(SECOND, '1970-01-01', s.starts) + s.minutes * 60) * 1000
        FROM demo_session s JOIN demo_club c ON c.k = s.club JOIN member m ON FIND_IN_SET(m.id, s.people);
    -- 처음 함께한 회원(다은), 연결이 끊겼다 다시 잡힌 회원(서준), 시간이 겹치는 기록(예준)
    INSERT INTO demo_seg (session, member, club_id, start_ms, end_ms)
        SELECT s.k, v.member, c.id, (TIMESTAMPDIFF(SECOND, '1970-01-01', s.starts) + v.from_min * 60) * 1000,
            (TIMESTAMPDIFF(SECOND, '1970-01-01', s.starts) + v.to_min * 60) * 1000
        FROM demo_session s JOIN demo_club c ON c.k = s.club JOIN (
            SELECT 1 AS session, 'demo_16' AS member, 20 AS from_min, 50 AS to_min
            UNION ALL SELECT 2, 'demo_staff', 0, 40 UNION ALL SELECT 2, 'demo_staff', 47, 100
            UNION ALL SELECT 3, 'demo_13', 0, 60 UNION ALL SELECT 3, 'demo_13', 55, 100) v ON v.session = s.k;
    UPDATE demo_seg SET token = LEFT(MD5(CONCAT('rally-demo:', club_id, ':', session, ':', member)), 16) WHERE session > 0;
    INSERT INTO group_proximity_lease (token, club_id, actor, issued_at_ms, expires_at_ms, stopped_at_ms)
        SELECT token, club_id, CONCAT('user:', member), MIN(start_ms) - 30000, MIN(start_ms) - 30000 + 7200000, MAX(end_ms) + 20000
        FROM demo_seg GROUP BY token, club_id, member;
    CREATE TEMPORARY TABLE demo_peer AS SELECT * FROM demo_seg;
    INSERT INTO group_proximity_observation (club_id, observer_token, peer_token, started_at_ms, ended_at_ms)
        SELECT DISTINCT a.club_id, a.token, b.token, GREATEST(a.start_ms, b.start_ms), LEAST(a.end_ms, b.end_ms)
        FROM demo_seg a JOIN demo_peer b ON b.session = a.session AND b.member <> a.member
        WHERE LEAST(a.end_ms, b.end_ms) - GREATEST(a.start_ms, b.start_ms) >= 10000;
    INSERT INTO group_proximity_activity (club_id, observation_a, observation_b, started_at_ms, ended_at_ms)
        SELECT a.club_id, a.id, b.id, GREATEST(a.started_at_ms, b.started_at_ms), LEAST(a.ended_at_ms, b.ended_at_ms)
        FROM demo_club c JOIN group_proximity_observation a ON a.club_id = c.id
        JOIN group_proximity_observation b ON b.club_id = a.club_id AND a.id < b.id
            AND a.observer_token = b.peer_token AND a.peer_token = b.observer_token
        WHERE LEAST(a.ended_at_ms, b.ended_at_ms) - GREATEST(a.started_at_ms, b.started_at_ms) >= 10000;

    -- 9. 공지, 게시글, 댓글
    INSERT INTO group_club_notice (club_id, title, body, created_at)
        SELECT c.id, v.title, v.body, now_utc - INTERVAL v.days DAY FROM demo_club c JOIN (
            SELECT 1 AS club, '체육관 이용 안내' AS title, '실내화를 꼭 준비해 주세요. 주차는 2시간 무료입니다.' AS body, 30 AS days
            UNION ALL SELECT 1, '이번 달 회비 납부 안내', '이번 달 회비는 말일까지 납부해 주세요.', 4
            UNION ALL SELECT 1, '자체 대회 참가 신청', '일정 탭에서 참석을 눌러 신청해 주세요.', 1
            UNION ALL SELECT 2, '겨울철 난방 안내', '오전에는 겉옷을 준비해 주세요.', 6
            UNION ALL SELECT 3, '새벽 출입 안내', '6시 20분부터 입장할 수 있습니다.', 12
            UNION ALL SELECT 5, '운영 종료 안내', '그동안 함께해 주셔서 감사합니다.', 11) v ON v.club = c.k;
    INSERT INTO demo_article VALUES
        (1, NULL, 1, 'demo_active', 'REVIEW', '수요 정기운동 후기', '오늘 복식 정말 재미있었습니다. 다음 주에도 만나요!', now_utc - INTERVAL 2 DAY),
        (2, NULL, 1, 'demo_member', 'GENERAL', '라켓 줄 추천 부탁드려요', '초보가 쓰기 좋은 줄을 추천해 주세요.', now_utc - INTERVAL 5 DAY),
        (3, NULL, 1, 'demo_owner', 'GENERAL', '셔틀콕 공동구매 하실 분', '댓글로 수량을 남겨 주세요.', now_utc - INTERVAL 8 DAY),
        (4, NULL, 2, 'demo_multi', 'REVIEW', '토요 모임 후기', '새로 오신 분들 덕분에 분위기가 좋았습니다.', now_utc - INTERVAL 3 DAY),
        (5, NULL, 3, 'demo_bundang', 'GENERAL', '다음 달 코트 배정', '1번, 2번 코트를 사용합니다.', now_utc - INTERVAL 9 DAY);
    SET i = 1;
    WHILE i <= 5 DO
        INSERT INTO group_club_post (club_id, actor, category, title, body, created_at)
        SELECT c.id, CONCAT('user:', a.author), a.category, a.title, a.body, a.written
        FROM demo_article a JOIN demo_club c ON c.k = a.club WHERE a.k = i;
        UPDATE demo_article SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO group_club_comment (post_id, actor, body, created_at)
        SELECT a.id, v.actor, v.body, a.written + INTERVAL v.hours HOUR FROM demo_article a JOIN (
            SELECT 1 AS post, 'user:demo_repeat' AS actor, '다음엔 제가 이깁니다!' AS body, 1 AS hours
            UNION ALL SELECT 1, 'user:demo_owner', '수고하셨습니다.', 2
            UNION ALL SELECT 2, 'user:demo_staff', 'BG65로 시작해 보세요.', 3
            UNION ALL SELECT 3, 'user:demo_13', '두 통 신청합니다.', 5
            UNION ALL SELECT 4, 'user:demo_bucheon', '다음 주에도 오세요!', 1) v ON v.post = a.k;

    -- 10. 회비, 모임비 정산, 장부
    INSERT INTO demo_fee VALUES
        (1, NULL, 1, CONCAT('MONTH:', DATE_FORMAT(today - INTERVAL 1 MONTH, '%Y-%m')), NULL,
         CONCAT(DATE_FORMAT(today - INTERVAL 1 MONTH, '%Y-%m'), ' 월 회비'), LAST_DAY(today - INTERVAL 1 MONTH), 35000, 'demo_19'),
        (2, NULL, 1, CONCAT('MONTH:', DATE_FORMAT(today, '%Y-%m')), NULL,
         CONCAT(DATE_FORMAT(today, '%Y-%m'), ' 월 회비'), LAST_DAY(today), 35000, 'demo_member,demo_new,demo_15,demo_19,demo_20'),
        (3, NULL, 1, NULL, 1, NULL, today + INTERVAL 7 DAY, 5000, 'demo_repeat,demo_member'),
        (4, NULL, 1, NULL, 3, NULL, today - INTERVAL 3 DAY, 5000, ''),
        (5, NULL, 2, CONCAT('MONTH:', DATE_FORMAT(today, '%Y-%m')), NULL,
         CONCAT(DATE_FORMAT(today, '%Y-%m'), ' 월 회비'), LAST_DAY(today), 20000, 'demo_multi,demo_23');
    UPDATE demo_fee f JOIN demo_event e ON e.k = f.event
        SET f.batch_key = CONCAT('EVENT:', e.id), f.title = CONCAT('모임 비용 분담 · ', e.title) WHERE f.k IN (3, 4);
    SET i = 1;
    WHILE i <= 5 DO
        INSERT INTO group_fee_batch (club_id, batch_key, event_id, title, due_on)
        SELECT c.id, f.batch_key, e.id, f.title, f.due FROM demo_fee f JOIN demo_club c ON c.k = f.club
        LEFT JOIN demo_event e ON e.k = f.event WHERE f.k = i;
        UPDATE demo_fee SET id = LAST_INSERT_ID() WHERE k = i;
        SET i = i + 1;
    END WHILE;
    INSERT INTO group_fee_line (batch_id, actor, amount, paid_at)
        SELECT f.id, CONCAT('user:', m.id), f.amount, IF(FIND_IN_SET(m.id, f.unpaid), NULL, now_utc - INTERVAL 1 DAY)
        FROM demo_fee f JOIN demo_club c ON c.k = f.club LEFT JOIN demo_event e ON e.k = f.event
        JOIN member m ON IF(f.event IS NULL, m.id = c.owner OR FIND_IN_SET(m.id, c.members), FIND_IN_SET(m.id, e.people));
    INSERT INTO group_club_ledger (club_id, direction, title, amount, booked_on, request_key)
        SELECT c.id, v.direction, v.title, v.amount, today - INTERVAL v.days DAY, MD5(CONCAT('rally-demo:', c.id, v.title))
        FROM demo_club c JOIN (
            SELECT 1 AS club, 'INCOME' AS direction, '게스트비' AS title, 15000 AS amount, 1 AS days
            UNION ALL SELECT 1, 'EXPENSE', '셔틀콕 10통', 180000, 2
            UNION ALL SELECT 1, 'EXPENSE', '체육관 대관료', 240000, 5
            UNION ALL SELECT 2, 'EXPENSE', '음료 구입', 23000, 3) v ON v.club = c.k;

    -- 11. 파트너 조건, 관심 목록, 알림
    INSERT INTO group_partner_preference (actor, location_hint, game_format, activity_period)
        SELECT v.actor, v.place, v.format, v.period FROM (
            SELECT 'user:demo_active' AS actor, '송파' AS place, 'DOUBLES' AS format, 'EVENING' AS period
            UNION ALL SELECT 'user:demo_member', '송파', 'SINGLES', 'EVENING') v
        WHERE NOT EXISTS (SELECT 1 FROM group_partner_preference p WHERE p.actor = v.actor COLLATE utf8mb4_bin);
    INSERT INTO group_saved_club (actor, club_id) SELECT 'user:demo_noclub', id FROM demo_club WHERE k IN (1, 4);
    INSERT INTO group_saved_recruitment (actor, recruitment_id) SELECT 'user:demo_member', id FROM demo_post WHERE k IN (4, 7);
    INSERT INTO group_inbox (actor, kind, title, club_id, recruitment_id, created_at)
        SELECT 'user:demo_owner', 'CLUB', '새 동호회 가입 신청', c.id, p.id, now_utc - INTERVAL 3 HOUR
        FROM demo_club c JOIN demo_post p ON p.k = 1 WHERE c.k = 1;
    INSERT INTO group_inbox (actor, kind, title, club_id, created_at, read_at)
        SELECT 'user:demo_member', 'CLUB', '새 공지 · 자체 대회 참가 신청', id, now_utc - INTERVAL 1 DAY, now_utc FROM demo_club WHERE k = 1;
    INSERT INTO group_inbox (actor, kind, title, club_id, created_at)
        SELECT 'user:demo_owner', 'EVENT', '내 영상 분석 공유 동의 요청 · 수요 정기운동', id, now_utc - INTERVAL 1 DAY FROM demo_club WHERE k = 1;
    COMMIT;

    SELECT c.name AS '동호회', (SELECT COUNT(*) FROM group_club_member m WHERE m.club_id = c.id AND m.status = 'MEMBER') + 1 AS '회원',
        (SELECT COUNT(*) FROM group_club_event e WHERE e.club_id = c.id) AS '일정',
        (SELECT COUNT(*) FROM group_proximity_activity a WHERE a.club_id = c.id) AS '근접 기록'
    FROM group_club c WHERE c.name LIKE '[TEST]%' AND c.owner LIKE 'user:demo\_%' ORDER BY c.id;
    DROP TEMPORARY TABLE IF EXISTS demo_club, demo_event, demo_post, demo_match, demo_video, demo_article,
        demo_session, demo_seg, demo_peer, demo_fee;
END seed$$
DELIMITER ;
CALL rally_seed_group_demo(@rally_demo_reference_kst);
DROP PROCEDURE rally_seed_group_demo;
SET @rally_demo_reference_kst = NULL;
