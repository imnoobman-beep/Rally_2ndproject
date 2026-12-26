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
        java.util.Set<String> notified = new java.util.HashSet<>();
        for (String actor : recipients) {
            if (!actor.equals(sender) && notified.add(actor)) send(actor, kind, title, clubId, recruitmentId);
        }
    }

    /** Keeps one alert per conversation, moved to the top, so a busy chat does not flood the inbox. */
    public void sendTalk(String actor, String title, Long clubId, long recruitmentId) {
        String key = "TALK:" + recruitmentId;
        jdbc.update("DELETE FROM group_inbox WHERE actor = ? AND reminder_key = ?", actor, key);
        jdbc.update("INSERT INTO group_inbox (actor, kind, title, club_id, recruitment_id, reminder_key, created_at) "
                + "VALUES (?, 'RECRUITMENT', ?, ?, ?, ?, UTC_TIMESTAMP(3))", actor, title, clubId, recruitmentId, key);
    }

    /** One invitation per recruitment, however often the author repeats it. */
    public void invite(String actor, String title, Long clubId, long recruitmentId) {
        jdbc.update("INSERT INTO group_inbox (actor, kind, title, club_id, recruitment_id, reminder_key, created_at) "
                + "VALUES (?, 'RECRUITMENT', ?, ?, ?, ?, UTC_TIMESTAMP(3))" + KEEP_ORIGINAL,
                actor, title, clubId, recruitmentId, "INVITE:" + recruitmentId);
    }

    public void readTalk(String actor, long recruitmentId) {
        jdbc.update("UPDATE group_inbox SET read_at = UTC_TIMESTAMP(3) WHERE actor = ? AND reminder_key = ? AND read_at IS NULL",
                actor, "TALK:" + recruitmentId);
    }

    public int unread(String actor) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM group_inbox WHERE actor = ? AND kind <> 'COMPETITION' AND read_at IS NULL",
                Integer.class, actor);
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
                + "LEFT JOIN group_club_recruitment cr ON cr.recruitment_id = p.id "
                + "LEFT JOIN group_club c ON c.id = cr.club_id "
                + "WHERE f.actor = ? AND COALESCE(r.lifecycle, 'ACTIVE') = 'ACTIVE' AND COALESCE(er.cancelled, FALSE) = FALSE "
                + "AND o.actor <> f.actor "
                + "AND (p.recruitment_type NOT IN ('MEMBER','GUEST') OR (c.id IS NOT NULL AND c.owner <> f.actor "
                + "AND NOT EXISTS (SELECT 1 FROM group_club_member m WHERE m.club_id = c.id AND m.actor = f.actor "
                + "AND (m.status = 'MEMBER' OR (p.recruitment_type = 'MEMBER' AND m.status = 'PENDING'))))) "
                + "AND NOT EXISTS (SELECT 1 FROM group_post_applicant a WHERE a.recruitment_id = p.id AND a.actor = f.actor AND a.status IN ('PENDING','APPROVED')) "
                + "AND (p.recruitment_type <> 'GUEST' OR (r.event_id IS NOT NULL "
                + "AND NOT EXISTS (SELECT 1 FROM group_event_participant ep WHERE ep.event_id = r.event_id AND ep.actor = f.actor) "
                + "AND (er.capacity IS NULL OR "
                + "er.capacity > (SELECT COUNT(*) FROM group_event_participant ep WHERE ep.event_id = r.event_id)))) "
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
        int changed = jdbc.update("UPDATE group_inbox SET read_at = COALESCE(read_at, UTC_TIMESTAMP(3)) WHERE actor = ? AND id = ?",
                actor, id);
        return changed == 1 || Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM group_inbox WHERE actor = ? AND id = ?)", Boolean.class, actor, id));
    }
}
