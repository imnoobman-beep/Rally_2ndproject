-- group-demo-seed.sql로 만든 테스트 데이터만 삭제한다. 개발 DB 전용. Tomcat을 중지하고 실행한다.
-- 대상: demo_ 계정(@rally.test)이 운영하는 [TEST] 동호회와 그 안의 기록, demo_ 계정이 등록한 모집·경기·영상.
-- 팀원이 [TEST] 동호회나 demo_ 계정의 모집·경기에 남긴 참가·댓글·리뷰도 함께 삭제된다.
-- 그 밖의 동호회·경기·회원은 삭제하지 않는다. 다른 데이터에서 아직 쓰는 demo_ 계정은 남기고 결과에 표시한다.
USE rally;

DROP PROCEDURE IF EXISTS rally_cleanup_group_demo;
DELIMITER $$
CREATE PROCEDURE rally_cleanup_group_demo()
SQL SECURITY INVOKER
BEGIN
    DECLARE previous_safe_updates INT DEFAULT @@SESSION.SQL_SAFE_UPDATES;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET SESSION SQL_SAFE_UPDATES = previous_safe_updates;
        RESIGNAL;
    END;
    SET SESSION SQL_SAFE_UPDATES = 0;

    DROP TEMPORARY TABLE IF EXISTS demo_account, demo_club, demo_event, demo_post, demo_used;
    CREATE TEMPORARY TABLE demo_account (id VARCHAR(50) PRIMARY KEY, actor VARCHAR(191) COLLATE utf8mb4_bin UNIQUE) DEFAULT CHARACTER SET utf8mb4;
    CREATE TEMPORARY TABLE demo_club (id BIGINT PRIMARY KEY);
    CREATE TEMPORARY TABLE demo_event (id BIGINT PRIMARY KEY);
    CREATE TEMPORARY TABLE demo_post (id BIGINT PRIMARY KEY);
    CREATE TEMPORARY TABLE demo_used (actor VARCHAR(191) COLLATE utf8mb4_bin PRIMARY KEY) DEFAULT CHARACTER SET utf8mb4;

    START TRANSACTION;
    INSERT INTO demo_account SELECT id, CONCAT('user:', id) FROM member WHERE id LIKE 'demo\_%' AND email LIKE '%@rally.test';
    INSERT INTO demo_club SELECT c.id FROM group_club c JOIN demo_account a ON a.actor = c.owner WHERE c.name LIKE '[TEST]%';
    INSERT INTO demo_event SELECT e.id FROM group_club_event e JOIN demo_club c ON c.id = e.club_id;
    INSERT INTO demo_post SELECT r.recruitment_id FROM group_club_recruitment r JOIN demo_club c ON c.id = r.club_id;
    INSERT IGNORE INTO demo_post SELECT o.recruitment_id FROM group_recruitment_owner o JOIN demo_account a ON a.actor = o.actor
        WHERE NOT EXISTS (SELECT 1 FROM group_club_recruitment r WHERE r.recruitment_id = o.recruitment_id);

    -- 경기와 영상은 테스트 계정이 등록한 것만 삭제하고, 팀원의 경기와 영상은 연결만 해제한다.
    DELETE FROM group_analysis_link WHERE event_id IN (SELECT id FROM demo_event) OR recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_match_link WHERE event_id IN (SELECT id FROM demo_event) OR recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM analysis_job WHERE member_id IN (SELECT id FROM demo_account) AND title LIKE '[TEST]%';
    DELETE FROM match_entry WHERE host_id IN (SELECT id FROM demo_account) AND title LIKE '[TEST]%';

    DELETE FROM group_venue_review WHERE event_id IN (SELECT id FROM demo_event);
    DELETE FROM group_proximity_activity WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_proximity_observation WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_proximity_lease WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_club_ledger WHERE club_id IN (SELECT id FROM demo_club);
    DELETE l FROM group_fee_line l JOIN group_fee_batch b ON b.id = l.batch_id JOIN demo_club c ON c.id = b.club_id;
    DELETE FROM group_fee_batch WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_inbox WHERE club_id IN (SELECT id FROM demo_club) OR recruitment_id IN (SELECT id FROM demo_post)
        OR actor IN (SELECT actor FROM demo_account);
    DELETE FROM group_saved_recruitment WHERE recruitment_id IN (SELECT id FROM demo_post) OR actor IN (SELECT actor FROM demo_account);
    DELETE FROM group_saved_club WHERE club_id IN (SELECT id FROM demo_club) OR actor IN (SELECT actor FROM demo_account);
    DELETE FROM group_partner_preference WHERE actor IN (SELECT actor FROM demo_account);
    DELETE FROM group_event_checkin WHERE event_id IN (SELECT id FROM demo_event);
    DELETE FROM group_event_waitlist WHERE event_id IN (SELECT id FROM demo_event);
    DELETE FROM group_club_attendance WHERE event_id IN (SELECT id FROM demo_event);
    DELETE FROM group_club_post WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_membership_past_application WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_membership_source WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_recruitment_talk WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_application WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_recruitment_rules WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_recruitment_owner WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_club_recruitment WHERE recruitment_id IN (SELECT id FROM demo_post);
    DELETE FROM group_recruitment WHERE id IN (SELECT id FROM demo_post);
    DELETE FROM group_club_event_rules WHERE event_id IN (SELECT id FROM demo_event);
    DELETE FROM group_club_event WHERE id IN (SELECT id FROM demo_event);
    DELETE FROM group_club_notice WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_club_member WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_club_profile WHERE club_id IN (SELECT id FROM demo_club);
    DELETE FROM group_club WHERE id IN (SELECT id FROM demo_club);

    -- 테스트 계정이 다른 동호회나 경기에 남긴 기록은 그대로 두고 계정도 유지한다.
    INSERT IGNORE INTO demo_used SELECT owner FROM group_club;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_club_member;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_club_attendance;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_event_checkin;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_event_waitlist;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_club_post;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_club_comment;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_recruitment_owner;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_application;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_recruitment_talk;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_fee_line;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_proximity_lease;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_match_link;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_analysis_link;
    INSERT IGNORE INTO demo_used SELECT subject FROM group_analysis_link;
    INSERT IGNORE INTO demo_used SELECT actor FROM group_venue_review;
    INSERT IGNORE INTO demo_used SELECT CONCAT('user:', host_id) FROM match_entry WHERE host_id IS NOT NULL;
    INSERT IGNORE INTO demo_used SELECT CONCAT('user:', member_id) FROM match_participant;
    INSERT IGNORE INTO demo_used SELECT CONCAT('user:', member_id) FROM match_journal;
    INSERT IGNORE INTO demo_used SELECT CONCAT('user:', member_id) FROM venue_review;
    INSERT IGNORE INTO demo_used SELECT CONCAT('user:', member_id) FROM analysis_job WHERE member_id IS NOT NULL;
    DELETE m FROM member m JOIN demo_account a ON a.id = m.id
        WHERE NOT EXISTS (SELECT 1 FROM demo_used u WHERE u.actor = a.actor);
    COMMIT;
    SET SESSION SQL_SAFE_UPDATES = previous_safe_updates;

    SELECT COUNT(*) AS '남은 테스트 계정', COALESCE(GROUP_CONCAT(m.id), '') AS '다른 데이터에서 사용 중'
        FROM member m JOIN demo_account a ON a.id = m.id;
    DROP TEMPORARY TABLE IF EXISTS demo_account, demo_club, demo_event, demo_post, demo_used;
END$$
DELIMITER ;
CALL rally_cleanup_group_demo();
DROP PROCEDURE rally_cleanup_group_demo;
