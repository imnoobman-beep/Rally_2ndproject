package com.rally.group.dao;

import com.rally.group.dto.ClubCommunity.*;
import com.rally.group.security.GroupActor;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class ClubCommunityDao {
    private final JdbcTemplate jdbc;

    public ClubCommunityDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public Membership membership(long clubId, String actor) {
        return jdbc.query("SELECT status FROM group_club_member WHERE club_id = ? AND actor = ?",
                (row, index) -> Membership.valueOf(row.getString("status")), clubId, actor)
                .stream().findFirst().orElse(Membership.NONE);
    }

    public void join(long clubId, String actor) {
        jdbc.update("INSERT INTO group_club_member (club_id, actor, status) VALUES (?, ?, 'PENDING')", clubId, actor);
    }

    public List<MemberRequest> pending(long clubId) {
        return jdbc.query("SELECT id, actor FROM group_club_member WHERE club_id = ? AND status = 'PENDING' ORDER BY id",
                (row, index) -> new MemberRequest(row.getLong("id"), GroupActor.label(row.getString("actor"))), clubId);
    }

    public boolean decide(long clubId, long memberId, Membership status) {
        return jdbc.update("UPDATE group_club_member SET status = ? WHERE club_id = ? AND id = ? AND status = 'PENDING'",
                status.name(), clubId, memberId) == 1;
    }

    public void leave(long clubId, String actor) {
        jdbc.update("DELETE FROM group_club_attendance WHERE actor = ? "
                + "AND event_id IN (SELECT id FROM group_club_event WHERE club_id = ? AND starts_at_utc > ?)",
                actor, clubId, LocalDateTime.now(ZoneOffset.UTC));
        jdbc.update("DELETE FROM group_club_member WHERE club_id = ? AND actor = ?", clubId, actor);
    }

    public void addNotice(long clubId, String title, String body) {
        jdbc.update("INSERT INTO group_club_notice (club_id, title, body) VALUES (?, ?, ?)", clubId, title, body);
    }

    public List<Notice> notices(long clubId) {
        return jdbc.query("SELECT id, title, body FROM group_club_notice WHERE club_id = ? ORDER BY id DESC",
                (row, index) -> new Notice(row.getLong("id"), row.getString("title"), row.getString("body")), clubId);
    }

    public void addEvent(long clubId, String title, LocalDateTime startsAt, String venue) {
        jdbc.update("INSERT INTO group_club_event (club_id, title, starts_at_utc, venue) VALUES (?, ?, ?, ?)",
                clubId, title, startsAt, venue);
    }

    public List<Event> events(long clubId, String actor) {
        return jdbc.query("SELECT e.id, e.title, e.starts_at_utc, e.venue, "
                        + "(SELECT COUNT(*) FROM group_club_attendance a WHERE a.event_id = e.id) AS attendees, "
                        + "EXISTS (SELECT 1 FROM group_club_attendance a WHERE a.event_id = e.id AND a.actor = ?) AS attending "
                        + "FROM group_club_event e WHERE e.club_id = ? ORDER BY e.starts_at_utc, e.id",
                (row, index) -> new Event(row.getLong("id"), row.getString("title"),
                        row.getObject("starts_at_utc", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                        row.getString("venue"), row.getInt("attendees"), row.getBoolean("attending")), actor, clubId);
    }

    public Optional<LocalDateTime> eventStart(long clubId, long eventId) {
        return jdbc.query("SELECT starts_at_utc FROM group_club_event WHERE club_id = ? AND id = ?",
                (row, index) -> row.getObject("starts_at_utc", LocalDateTime.class), clubId, eventId).stream().findFirst();
    }

    public void setAttendance(long eventId, String actor, boolean attending) {
        if (attending) {
            int exists = jdbc.queryForObject("SELECT COUNT(*) FROM group_club_attendance WHERE event_id = ? AND actor = ?",
                    Integer.class, eventId, actor);
            if (exists == 0) {
                jdbc.update("INSERT INTO group_club_attendance (event_id, actor) VALUES (?, ?)", eventId, actor);
            }
        } else {
            jdbc.update("DELETE FROM group_club_attendance WHERE event_id = ? AND actor = ?", eventId, actor);
        }
    }
}
