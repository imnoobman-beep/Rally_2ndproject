-- 자동 통합 테스트 전용: verify-group-workspace.py가 격리 DB에서만 실행한다.
-- 일반 팀원 DB에서는 실행 금지. 모든 모임 데이터가 삭제된다.
USE rally;

DELIMITER $$
DROP PROCEDURE IF EXISTS rally_reset_group_data$$
CREATE PROCEDURE rally_reset_group_data()
SQL SECURITY INVOKER
BEGIN
    DECLARE previous_safe_updates INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET SESSION SQL_SAFE_UPDATES = previous_safe_updates;
        RESIGNAL;
    END;
    SET previous_safe_updates = @@SESSION.SQL_SAFE_UPDATES;

    -- 스키마가 누락되었거나 트랜잭션을 지원하지 않으면 삭제를 시작하지 않는다.
    IF (SELECT COUNT(*) FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = 'rally' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB'
          AND TABLE_NAME IN (
            'group_post',
            'group_recruitment',
            'group_club',
            'group_club_recruitment',
            'group_recruitment_owner',
            'group_application',
            'group_recruitment_talk',
            'group_club_member',
            'group_club_notice',
            'group_club_event',
            'group_club_attendance',
            'group_event_waitlist',
            'group_club_profile',
            'group_club_event_rules',
            'group_recruitment_rules',
            'group_membership_source',
            'group_membership_past_application',
            'group_club_post',
            'group_club_comment',
            'group_event_checkin',
            'group_saved_club',
            'group_saved_recruitment',
            'group_inbox',
            'group_fee_batch',
            'group_fee_line',
            'group_club_ledger',
            'group_partner_preference',
            'group_competition',
            'group_competition_club',
            'group_proximity_activity',
            'group_proximity_observation',
            'group_proximity_lease',
            'group_proximity_setting',
            'group_competition_fixture',
            'group_analysis_link',
            'group_match_link',
            'group_venue_review'
          )) <> 37 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Run group-schema.sql first; all group tables must be InnoDB';
    END IF;

    -- 다른 기능 또는 스키마에서 참조하는 경우 연쇄 삭제 위험을 방지한다.
    IF EXISTS (SELECT 1 FROM information_schema.KEY_COLUMN_USAGE
        WHERE REFERENCED_TABLE_SCHEMA = 'rally'
          AND REFERENCED_TABLE_NAME IN (
            'group_post',
            'group_recruitment',
            'group_club',
            'group_club_recruitment',
            'group_recruitment_owner',
            'group_application',
            'group_recruitment_talk',
            'group_club_member',
            'group_club_notice',
            'group_club_event',
            'group_club_attendance',
            'group_event_waitlist',
            'group_club_profile',
            'group_club_event_rules',
            'group_recruitment_rules',
            'group_membership_source',
            'group_membership_past_application',
            'group_club_post',
            'group_club_comment',
            'group_event_checkin',
            'group_saved_club',
            'group_saved_recruitment',
            'group_inbox',
            'group_fee_batch',
            'group_fee_line',
            'group_club_ledger',
            'group_partner_preference',
            'group_competition',
            'group_competition_club',
            'group_proximity_activity',
            'group_proximity_observation',
            'group_proximity_lease',
            'group_proximity_setting',
            'group_competition_fixture',
            'group_analysis_link',
            'group_match_link',
            'group_venue_review',
            'group_demo_seed_state'
          ) AND (TABLE_SCHEMA <> 'rally' OR TABLE_NAME NOT IN (
            'group_post',
            'group_recruitment',
            'group_club',
            'group_club_recruitment',
            'group_recruitment_owner',
            'group_application',
            'group_recruitment_talk',
            'group_club_member',
            'group_club_notice',
            'group_club_event',
            'group_club_attendance',
            'group_event_waitlist',
            'group_club_profile',
            'group_club_event_rules',
            'group_recruitment_rules',
            'group_membership_source',
            'group_membership_past_application',
            'group_club_post',
            'group_club_comment',
            'group_event_checkin',
            'group_saved_club',
            'group_saved_recruitment',
            'group_inbox',
            'group_fee_batch',
            'group_fee_line',
            'group_club_ledger',
            'group_partner_preference',
            'group_competition',
            'group_competition_club',
            'group_proximity_activity',
            'group_proximity_observation',
            'group_proximity_lease',
            'group_proximity_setting',
            'group_competition_fixture',
            'group_analysis_link',
            'group_match_link',
            'group_venue_review',
            'group_demo_seed_state'
          ))) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'External foreign key references group tables; reset aborted';
    END IF;

    SET SESSION SQL_SAFE_UPDATES = 0;
    START TRANSACTION;
    DELETE FROM group_analysis_link;
    DELETE FROM group_match_link;
    DELETE FROM group_venue_review;
    DELETE FROM group_proximity_activity;
    DELETE FROM group_proximity_observation;
    DELETE FROM group_proximity_lease;
    DELETE FROM group_proximity_setting;
    DELETE FROM group_competition_fixture;
    DELETE FROM group_competition_club;
    DELETE FROM group_competition;
    DELETE FROM group_partner_preference;
    DELETE FROM group_club_ledger;
    DELETE FROM group_fee_line;
    DELETE FROM group_fee_batch;
    DELETE FROM group_inbox;
    DELETE FROM group_saved_recruitment;
    DELETE FROM group_saved_club;
    DELETE FROM group_event_checkin;
    DELETE FROM group_club_comment;
    DELETE FROM group_club_post;
    DELETE FROM group_membership_past_application;
    DELETE FROM group_membership_source;
    DELETE FROM group_recruitment_rules;
    DELETE FROM group_club_event_rules;
    DELETE FROM group_club_profile;
    DELETE FROM group_club_attendance;
    DELETE FROM group_event_waitlist;
    DELETE FROM group_club_event;
    DELETE FROM group_club_notice;
    DELETE FROM group_club_member;
    DELETE FROM group_recruitment_talk;
    DELETE FROM group_application;
    DELETE FROM group_recruitment_owner;
    DELETE FROM group_club_recruitment;
    DELETE FROM group_club;
    DELETE FROM group_recruitment;
    DELETE FROM group_post;
    COMMIT;
    SET SESSION SQL_SAFE_UPDATES = previous_safe_updates;
    -- 더미데이터 전용 관리 테이블은 더 이상 사용하지 않는다.
    DROP TABLE IF EXISTS group_demo_seed_state;
END$$
DELIMITER ;

CALL rally_reset_group_data();
DROP PROCEDURE IF EXISTS rally_reset_group_data;
DROP PROCEDURE IF EXISTS rally_seed_group_demo_v1;

-- 초기화 결과: 모든 행 수가 0이어야 한다.
SELECT 'group_post' AS table_name, COUNT(*) AS row_count FROM group_post
UNION ALL
SELECT 'group_recruitment' AS table_name, COUNT(*) AS row_count FROM group_recruitment
UNION ALL
SELECT 'group_club' AS table_name, COUNT(*) AS row_count FROM group_club
UNION ALL
SELECT 'group_club_recruitment' AS table_name, COUNT(*) AS row_count FROM group_club_recruitment
UNION ALL
SELECT 'group_recruitment_owner' AS table_name, COUNT(*) AS row_count FROM group_recruitment_owner
UNION ALL
SELECT 'group_application' AS table_name, COUNT(*) AS row_count FROM group_application
UNION ALL
SELECT 'group_recruitment_talk' AS table_name, COUNT(*) AS row_count FROM group_recruitment_talk
UNION ALL
SELECT 'group_club_member' AS table_name, COUNT(*) AS row_count FROM group_club_member
UNION ALL
SELECT 'group_club_notice' AS table_name, COUNT(*) AS row_count FROM group_club_notice
UNION ALL
SELECT 'group_club_event' AS table_name, COUNT(*) AS row_count FROM group_club_event
UNION ALL
SELECT 'group_club_attendance' AS table_name, COUNT(*) AS row_count FROM group_club_attendance
UNION ALL
SELECT 'group_event_waitlist' AS table_name, COUNT(*) AS row_count FROM group_event_waitlist
UNION ALL
SELECT 'group_club_profile' AS table_name, COUNT(*) AS row_count FROM group_club_profile
UNION ALL
SELECT 'group_club_event_rules' AS table_name, COUNT(*) AS row_count FROM group_club_event_rules
UNION ALL
SELECT 'group_recruitment_rules' AS table_name, COUNT(*) AS row_count FROM group_recruitment_rules
UNION ALL
SELECT 'group_membership_source' AS table_name, COUNT(*) AS row_count FROM group_membership_source
UNION ALL
SELECT 'group_membership_past_application' AS table_name, COUNT(*) AS row_count FROM group_membership_past_application
UNION ALL
SELECT 'group_club_post' AS table_name, COUNT(*) AS row_count FROM group_club_post
UNION ALL
SELECT 'group_club_comment' AS table_name, COUNT(*) AS row_count FROM group_club_comment
UNION ALL
SELECT 'group_event_checkin' AS table_name, COUNT(*) AS row_count FROM group_event_checkin
UNION ALL
SELECT 'group_saved_club' AS table_name, COUNT(*) AS row_count FROM group_saved_club
UNION ALL
SELECT 'group_saved_recruitment' AS table_name, COUNT(*) AS row_count FROM group_saved_recruitment
UNION ALL
SELECT 'group_inbox' AS table_name, COUNT(*) AS row_count FROM group_inbox
UNION ALL
SELECT 'group_fee_batch' AS table_name, COUNT(*) AS row_count FROM group_fee_batch
UNION ALL
SELECT 'group_fee_line' AS table_name, COUNT(*) AS row_count FROM group_fee_line
UNION ALL
SELECT 'group_club_ledger' AS table_name, COUNT(*) AS row_count FROM group_club_ledger
UNION ALL
SELECT 'group_partner_preference' AS table_name, COUNT(*) AS row_count FROM group_partner_preference
UNION ALL
SELECT 'group_competition' AS table_name, COUNT(*) AS row_count FROM group_competition
UNION ALL
SELECT 'group_competition_club' AS table_name, COUNT(*) AS row_count FROM group_competition_club
UNION ALL
SELECT 'group_competition_fixture' AS table_name, COUNT(*) AS row_count FROM group_competition_fixture
UNION ALL
SELECT 'group_proximity_activity' AS table_name, COUNT(*) AS row_count FROM group_proximity_activity
UNION ALL
SELECT 'group_proximity_observation' AS table_name, COUNT(*) AS row_count FROM group_proximity_observation
UNION ALL
SELECT 'group_proximity_lease' AS table_name, COUNT(*) AS row_count FROM group_proximity_lease
UNION ALL
SELECT 'group_analysis_link' AS table_name, COUNT(*) AS row_count FROM group_analysis_link
UNION ALL
SELECT 'group_match_link' AS table_name, COUNT(*) AS row_count FROM group_match_link
UNION ALL
SELECT 'group_venue_review' AS table_name, COUNT(*) AS row_count FROM group_venue_review;
