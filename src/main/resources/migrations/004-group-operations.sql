USE rally;

-- 004: 한 사람이 같은 일정에 회원·게스트로 중복 등록되어도 한 번만 집계합니다.
CREATE OR REPLACE VIEW group_event_participant AS
    SELECT event_id, actor, MAX(guest) AS guest FROM (
        SELECT event_id, actor, FALSE AS guest FROM group_club_attendance
        UNION ALL
        SELECT r.event_id, a.actor, TRUE AS guest
        FROM group_recruitment_rules r
        JOIN group_application a ON a.recruitment_id = r.recruitment_id AND a.status = 'APPROVED'
        WHERE r.event_id IS NOT NULL
    ) AS participants
    GROUP BY event_id, actor;
