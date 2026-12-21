package com.rally.group.dao;

import com.rally.group.dto.GroupPersonal.Alert;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class GroupAlertDao {
    private static final String REMINDER = "INSERT INTO group_inbox "
            + "(actor, kind, title, club_id, recruitment_id, reminder_key, created_at) ";
    private static final String KEEP_ORIGINAL = " ON DUPLICATE KEY UPDATE id = group_inbox.id";
    private final JdbcTemplate jdbc;

    public GroupAlertDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public void send(String actor, String kind, String title, Long clubId, Long recruitmentId) {
        jdbc.update("INSERT INTO group_inbox (actor, kind, title, club_id, recruitment_id, created_at) "
                + "VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP(3))", actor, kind, title, clubId, recruitmentId);
    }

    public void notifyOthers(Iterable<String> recipients, String sender, String kind, String title,
            Long clubId, Long recruitmentId) {
        for (String actor : recipients) {
            if (!actor.equals(sender)) send(actor, kind, title, clubId, recruitmentId);
        }
    }

    public void addReminders(String actor) {
        jdbc.update(REMINDER
                + "SELECT p.actor, 'EVENT', CONCAT('하루 이내 모임 · ', e.title), e.club_id, "
                + "(SELECT rr.recruitment_id FROM group_recruitment_rules rr JOIN group_application a "
                + "ON a.recruitment_id = rr.recruitment_id AND a.actor = p.actor AND a.status = 'APPROVED' "
                + "WHERE rr.event_id = e.id AND p.guest LIMIT 1), "
                + "CONCAT('EVENT:', e.id), UTC_TIMESTAMP(3) "
                + "FROM group_event_participant p JOIN group_club_event e ON e.id = p.event_id "
                + "LEFT JOIN group_club_event_rules r ON r.event_id = e.id "
                + "WHERE p.actor = ? AND COALESCE(r.cancelled, FALSE) = FALSE "
                + "AND e.starts_at_utc > UTC_TIMESTAMP(3) AND e.starts_at_utc <= UTC_TIMESTAMP(3) + INTERVAL 1 DAY"
                + KEEP_ORIGINAL, actor);
        jdbc.update(REMINDER
                + "SELECT f.actor, 'RECRUITMENT', CONCAT('관심 모집 마감 임박 · ', p.title), NULL, p.id, "
                + "CONCAT('RECRUITMENT:', p.id, ':', COALESCE(r.deadline_utc, p.starts_at_utc)), UTC_TIMESTAMP(3) "
                + "FROM group_saved_recruitment f JOIN group_recruitment p ON p.id = f.recruitment_id "
                + "JOIN group_recruitment_owner o ON o.recruitment_id = p.id "
                + "LEFT JOIN group_recruitment_rules r ON r.recruitment_id = p.id "
                + "LEFT JOIN group_club_event_rules er ON er.event_id = r.event_id "
                + "WHERE f.actor = ? AND COALESCE(r.lifecycle, 'ACTIVE') = 'ACTIVE' AND COALESCE(er.cancelled, FALSE) = FALSE "
                + "AND (p.recruitment_type <> 'GUEST' OR r.event_id IS NOT NULL) "
                + "AND p.capacity > (SELECT COUNT(*) FROM group_post_applicant WHERE recruitment_id = p.id AND status = 'APPROVED') "
                + "AND COALESCE(r.deadline_utc, p.starts_at_utc) > UTC_TIMESTAMP(3) "
                + "AND COALESCE(r.deadline_utc, p.starts_at_utc) <= UTC_TIMESTAMP(3) + INTERVAL 1 DAY"
                + KEEP_ORIGINAL, actor);
        jdbc.update(REMINDER
                + "SELECT l.actor, 'FINANCE', CONCAT('납부기한 임박 · ', b.title), b.club_id, NULL, "
                + "CONCAT('FEE:', l.id), UTC_TIMESTAMP(3) "
                + "FROM group_fee_line l JOIN group_fee_batch b ON b.id = l.batch_id "
                + "WHERE l.actor = ? AND l.paid_at IS NULL "
                + "AND b.due_on BETWEEN DATE(UTC_TIMESTAMP() + INTERVAL 9 HOUR) "
                + "AND DATE(UTC_TIMESTAMP() + INTERVAL 9 HOUR) + INTERVAL 3 DAY"
                + KEEP_ORIGINAL, actor);
    }

    public List<Alert> inbox(String actor, Long before) {
        return jdbc.query("SELECT id, kind, title, club_id, recruitment_id, created_at, read_at IS NOT NULL AS is_read "
                + "FROM group_inbox WHERE actor = ? AND kind <> 'COMPETITION' AND (? IS NULL OR id < ?) ORDER BY id DESC LIMIT 30",
                (row, index) -> new Alert(row.getLong("id"), row.getString("kind"), row.getString("title"),
                        row.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                        row.getObject("club_id", Long.class), row.getObject("recruitment_id", Long.class),
                        row.getBoolean("is_read")), actor, before, before);
    }

    public boolean read(String actor, Long id) {
        if (id == null) {
            jdbc.update("UPDATE group_inbox SET read_at = UTC_TIMESTAMP(3) WHERE actor = ? AND read_at IS NULL", actor);
            return true;
        }
        return jdbc.update("UPDATE group_inbox SET read_at = COALESCE(read_at, UTC_TIMESTAMP(3)) WHERE actor = ? AND id = ?",
                actor, id) == 1;
    }
}
