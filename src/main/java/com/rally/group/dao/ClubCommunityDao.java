package com.rally.group.dao;

import com.rally.group.dto.ClubCommunity.*;
import com.rally.group.dto.VenueInfo;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.stream.Collectors;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class ClubCommunityDao {
    private static final String EVENTS = "SELECT e.id, e.club_id, e.title, e.starts_at_utc, e.ends_at_utc, e.venue, e.venue_info, "
            + "c.name AS club_name, COALESCE(r.event_type, 'REGULAR') AS event_type, "
            + "COALESCE(r.deadline_utc, e.starts_at_utc) AS deadline, r.capacity, COALESCE(r.fee, 0) AS fee, "
            + "COALESCE(r.cancelled, FALSE) AS cancelled, g.recruitment_id AS guest_post, "
            + "(SELECT COUNT(*) FROM group_event_participant p WHERE p.event_id = e.id) AS attendees, "
            + "EXISTS (SELECT 1 FROM group_event_participant p WHERE p.event_id = e.id AND p.actor = ?) AS attending, "
            + "EXISTS (SELECT 1 FROM group_event_participant p WHERE p.event_id = e.id AND p.actor = ? AND p.guest) AS guest, "
            + "(SELECT COUNT(*) FROM group_event_waitlist w WHERE w.event_id = e.id) AS waitlist, "
            + "(SELECT COUNT(*) FROM group_event_waitlist w JOIN group_event_waitlist mine ON mine.event_id = w.event_id "
            + "AND mine.actor = ? WHERE w.event_id = e.id AND w.id <= mine.id) AS waiting_position "
            + "FROM group_club_event e JOIN group_club c ON c.id = e.club_id "
            + "LEFT JOIN group_club_event_rules r ON r.event_id = e.id "
            + "LEFT JOIN group_recruitment_rules g ON g.event_id = e.id AND g.lifecycle NOT IN ('CANCELLED', 'DELETED')";
    private final JdbcTemplate jdbc;

    public ClubCommunityDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public Membership membership(long clubId, String actor) {
        return jdbc.query("SELECT status FROM group_club_member WHERE club_id = ? AND actor = ?",
                (row, index) -> Membership.valueOf(row.getString(1)), clubId, actor)
                .stream().findFirst().orElse(Membership.NONE);
    }

    public void join(long clubId, String actor, Long postId, String message) {
        jdbc.update("INSERT INTO group_membership_past_application (recruitment_id, member_id, status) "
                        + "SELECT archived.recruitment_id, archived.member_id, archived.status FROM "
                        + "(SELECT s.recruitment_id, s.member_id, m.status FROM group_club_member m "
                        + "JOIN group_membership_source s ON s.member_id = m.id "
                        + "WHERE m.club_id = ? AND m.actor = ? AND NOT (s.recruitment_id <=> ?)) AS archived "
                        + "ON DUPLICATE KEY UPDATE status = archived.status", clubId, actor, postId);
        jdbc.update("INSERT INTO group_club_member (club_id, actor, status, message) VALUES (?, ?, 'PENDING', ?) AS fresh "
                + "ON DUPLICATE KEY UPDATE status = 'PENDING', message = fresh.message", clubId, actor, message);
        long id = jdbc.queryForObject("SELECT id FROM group_club_member WHERE club_id = ? AND actor = ?",
                Long.class, clubId, actor);
        if (postId == null) {
            jdbc.update("DELETE FROM group_membership_source WHERE member_id = ?", id);
        } else {
            jdbc.update("INSERT INTO group_membership_source (member_id, recruitment_id) VALUES (?, ?) AS new_source "
                    + "ON DUPLICATE KEY UPDATE recruitment_id = new_source.recruitment_id", id, postId);
        }
    }

    public List<MemberRequest> pending(long clubId) {
        return jdbc.query("SELECT a.id, a.message, " + MemberNames.levelColumns("m") + ", " + MemberNames.name("m") + " AS member_name FROM group_club_member a"
                        + MemberNames.join("m", "a.actor") + "WHERE a.club_id = ? AND a.status = 'PENDING' ORDER BY a.id",
                (row, index) -> {
                    MemberRequest request = new MemberRequest(row.getLong("id"), row.getString("member_name"), row.getString("message"));
                    request.level = MemberNames.level(row);
                    return request;
                }, clubId);
    }

    public List<String> members(long clubId) {
        return memberProfiles(clubId, false).stream().map(member -> member.name).collect(Collectors.toList());
    }

    public List<MemberProfile> memberProfiles(long clubId, boolean manager) {
        List<String> actors = new ArrayList<>();
        List<MemberProfile> profiles = jdbc.query("SELECT r.actor, r.manager, r.membership_id, r.staff, " + MemberNames.levelColumns("m") + ", " + MemberNames.name("m") + " AS member_name FROM ("
                        + "SELECT owner AS actor, TRUE AS manager, NULL AS membership_id, FALSE AS staff FROM group_club WHERE id = ? "
                        + "UNION ALL SELECT actor, FALSE AS manager, id, staff FROM group_club_member "
                        + "WHERE club_id = ? AND status = 'MEMBER') r" + MemberNames.join("m", "r.actor")
                        + "ORDER BY r.manager DESC, r.staff DESC, member_name, r.actor",
                (row, index) -> {
                    actors.add(row.getString("actor"));
                    MemberProfile profile = new MemberProfile(row.getString("member_name"), row.getBoolean("manager"),
                            manager ? row.getObject("membership_id", Long.class) : null);
                    profile.staff = row.getBoolean("staff");
                    profile.level = MemberNames.level(row);
                    return profile;
                }, clubId, clubId);
        if (!manager) return profiles;
        // Removing a member or handing over the club must not hit someone with the same nickname.
        Map<String, Long> sameName = profiles.stream()
                .collect(Collectors.groupingBy(profile -> profile.name, Collectors.counting()));
        for (int index = 0; index < profiles.size(); index++) {
            MemberProfile profile = profiles.get(index);
            if (sameName.get(profile.name) > 1) {
                MemberProfile distinct = new MemberProfile(MemberNames.withHint(profile.name, actors.get(index)),
                        profile.owner, profile.id);
                distinct.staff = profile.staff;
                distinct.level = profile.level;
                profiles.set(index, distinct);
            }
        }
        return profiles;
    }

    public List<String> memberActors(long clubId) {
        return jdbc.query("SELECT owner AS actor FROM group_club WHERE id = ? "
                        + "UNION ALL SELECT actor FROM group_club_member WHERE club_id = ? AND status = 'MEMBER'",
                (row, index) -> row.getString(1), clubId, clubId);
    }

    public List<String> eventActors(long eventId) {
        return jdbc.query("SELECT DISTINCT actor FROM group_event_participant WHERE event_id = ? ORDER BY actor",
                (row, index) -> row.getString(1), eventId);
    }

    public Optional<String> activeMemberActor(long clubId, long memberId) {
        return jdbc.query("SELECT actor FROM group_club_member WHERE club_id = ? AND id = ? AND status = 'MEMBER'",
                (row, index) -> row.getString(1), clubId, memberId).stream().findFirst();
    }

    public boolean isStaff(long clubId, String actor) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS (SELECT 1 FROM group_club_member "
                + "WHERE club_id = ? AND actor = ? AND status = 'MEMBER' AND staff)", Boolean.class, clubId, actor));
    }

    public List<String> staffActors(long clubId) {
        return jdbc.query("SELECT actor FROM group_club_member WHERE club_id = ? AND status = 'MEMBER' AND staff",
                (row, index) -> row.getString(1), clubId);
    }

    public void setStaff(long clubId, long memberId, boolean staff) {
        jdbc.update("UPDATE group_club_member SET staff = ? WHERE club_id = ? AND id = ? AND status = 'MEMBER'", staff, clubId, memberId);
    }

    public Optional<String> pendingActor(long clubId, long memberId) {
        return jdbc.query("SELECT actor FROM group_club_member WHERE club_id = ? AND id = ? AND status = 'PENDING'",
                (row, index) -> row.getString(1), clubId, memberId).stream().findFirst();
    }

    public Optional<Long> source(long memberId) {
        return jdbc.query("SELECT recruitment_id FROM group_membership_source WHERE member_id = ?",
                (row, index) -> row.getLong(1), memberId).stream().findFirst();
    }

    public boolean decide(long clubId, long memberId, Membership status) {
        return jdbc.update("UPDATE group_club_member SET status = ? WHERE club_id = ? AND id = ? AND status = 'PENDING'",
                status.name(), clubId, memberId) == 1;
    }

    public void cancelLinkedRequests(long postId) {
        jdbc.update("UPDATE group_club_member m JOIN group_membership_source s ON s.member_id = m.id "
                + "SET m.status = 'CANCELLED' WHERE s.recruitment_id = ? AND m.status = 'PENDING'", postId);
    }

    public void leave(long clubId, String actor) {
        jdbc.update("DELETE FROM group_club_attendance WHERE actor = ? "
                + "AND event_id IN (SELECT id FROM group_club_event WHERE club_id = ? AND starts_at_utc > UTC_TIMESTAMP(3))",
                actor, clubId);
        jdbc.update("DELETE FROM group_event_waitlist WHERE actor = ? "
                + "AND event_id IN (SELECT id FROM group_club_event WHERE club_id = ?)", actor, clubId);
        jdbc.update("UPDATE group_club_member SET status = 'CANCELLED', staff = FALSE WHERE club_id = ? AND actor = ?", clubId, actor);
        // A previously issued BLE lease must not revive if this member rejoins.
        long now = System.currentTimeMillis();
        jdbc.update("UPDATE group_proximity_lease SET stopped_at_ms = GREATEST(issued_at_ms, ?) "
                + "WHERE club_id = ? AND actor = ? AND stopped_at_ms IS NULL AND expires_at_ms > ?",
                now, clubId, actor, now);
    }

    public void addNotice(long clubId, String title, String body) {
        jdbc.update("INSERT INTO group_club_notice (club_id, title, body, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP(3))", clubId, title, body);
    }

    public List<Notice> notices(long clubId) {
        return jdbc.query("SELECT id, title, body, created_at, edited_at FROM group_club_notice WHERE club_id = ? ORDER BY id DESC",
                (row, index) -> new Notice(row.getLong("id"), row.getString("title"), row.getString("body"),
                        instant(row.getObject("created_at", LocalDateTime.class)),
                        instant(row.getObject("edited_at", LocalDateTime.class))), clubId);
    }

    private static String instant(LocalDateTime utc) {
        return utc == null ? null : utc.toInstant(ZoneOffset.UTC).toString();
    }

    public boolean editNotice(long clubId, long noticeId, String title, String body) {
        return jdbc.update("UPDATE group_club_notice SET title = ?, body = ?, edited_at = UTC_TIMESTAMP(3) WHERE club_id = ? AND id = ?",
                title, body, clubId, noticeId) == 1;
    }

    public boolean deleteNotice(long clubId, long noticeId) {
        return jdbc.update("DELETE FROM group_club_notice WHERE club_id = ? AND id = ?", clubId, noticeId) == 1;
    }

    /** Swaps the member rows around a handover. The owner is never also listed as a member. */
    public void handOver(long clubId, String from, String to) {
        // Keep the new owner's approved recruitment application as history before their member row is retired.
        jdbc.update("INSERT INTO group_membership_past_application (recruitment_id, member_id, status) "
                + "SELECT s.recruitment_id, s.member_id, 'APPROVED' FROM group_club_member m "
                + "JOIN group_membership_source s ON s.member_id = m.id WHERE m.club_id = ? AND m.actor = ? "
                + "ON DUPLICATE KEY UPDATE status = 'APPROVED'", clubId, to);
        jdbc.update("DELETE s FROM group_membership_source s JOIN group_club_member m ON m.id = s.member_id "
                + "WHERE m.club_id = ? AND m.actor = ?", clubId, to);
        jdbc.update("UPDATE group_club_member SET status = 'CANCELLED', staff = FALSE WHERE club_id = ? AND actor = ?", clubId, to);
        jdbc.update("INSERT INTO group_club_member (club_id, actor, status) VALUES (?, ?, 'MEMBER') "
                + "ON DUPLICATE KEY UPDATE status = 'MEMBER'", clubId, from);
        // Club posts are managed by their author, so they move along. A finished partner match keeps its two people.
        jdbc.update("UPDATE group_recruitment_owner o JOIN group_club_recruitment cr ON cr.recruitment_id = o.recruitment_id "
                + "JOIN group_recruitment p ON p.id = o.recruitment_id SET o.actor = ? WHERE cr.club_id = ? AND o.actor = ? "
                + "AND NOT (p.recruitment_type = 'PARTNER' AND EXISTS (SELECT 1 FROM group_application a "
                + "WHERE a.recruitment_id = p.id AND a.actor = ? AND a.status = 'APPROVED'))", to, clubId, from, to);
    }

    public List<String> pendingActors(long clubId) {
        return jdbc.query("SELECT actor FROM group_club_member WHERE club_id = ? AND status = 'PENDING'",
                (row, index) -> row.getString(1), clubId);
    }

    public void cancelPending(long clubId) {
        jdbc.update("UPDATE group_club_member SET status = 'CANCELLED' WHERE club_id = ? AND status = 'PENDING'", clubId);
    }

    public void stopProximity(long clubId) {
        long now = System.currentTimeMillis();
        jdbc.update("UPDATE group_proximity_lease SET stopped_at_ms = GREATEST(issued_at_ms, ?) "
                + "WHERE club_id = ? AND stopped_at_ms IS NULL AND expires_at_ms > ?", now, clubId, now);
    }

    public void addEvent(long clubId, String title, LocalDateTime startsAt, LocalDateTime endsAt, String venue, EventType type,
            LocalDateTime deadline, int capacity, int fee, VenueInfo venueInfo) {
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO group_club_event (club_id, title, starts_at_utc, ends_at_utc, venue, venue_info) VALUES (?, ?, ?, ?, ?, ?)",
                    Statement.RETURN_GENERATED_KEYS);
            statement.setLong(1, clubId);
            statement.setString(2, title);
            statement.setObject(3, startsAt);
            statement.setObject(4, endsAt);
            statement.setString(5, venue);
            statement.setString(6, VenueInfoStorage.write(venueInfo));
            return statement;
        }, keys);
        jdbc.update("INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee) VALUES (?, ?, ?, ?, ?)",
                Objects.requireNonNull(keys.getKey()).longValue(), type.name(), deadline, capacity, fee);
    }

    public void editEvent(long eventId, String title, LocalDateTime startsAt, LocalDateTime endsAt,
            String venue, EventType type, LocalDateTime deadline, int capacity, int fee, VenueInfo venueInfo) {
        jdbc.update("UPDATE group_club_event SET title = ?, starts_at_utc = ?, ends_at_utc = ?, venue = ?, venue_info = ? WHERE id = ?",
                title, startsAt, endsAt, venue, VenueInfoStorage.write(venueInfo), eventId);
        jdbc.update("INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee) "
                + "VALUES (?, ?, ?, ?, ?) AS changes ON DUPLICATE KEY UPDATE event_type = changes.event_type, "
                + "deadline_utc = changes.deadline_utc, capacity = changes.capacity, fee = changes.fee",
                eventId, type.name(), deadline, capacity, fee);
    }

    public Optional<Event> scheduledOccurrence(long clubId, String title, String venue, LocalDateTime startsAt) {
        return jdbc.query(EVENTS + " WHERE e.club_id = ? AND e.starts_at_utc = ? AND e.title = ? AND e.venue = ? "
                        + "AND COALESCE(r.cancelled, FALSE) = FALSE ORDER BY e.id LIMIT 1",
                eventMapper(false), null, null, null, clubId, startsAt, title, venue).stream().findFirst();
    }

    public List<CheckIn> checkIns(long eventId, String actor, boolean owner) {
        return jdbc.query("SELECT " + MemberNames.name("m") + " AS member_name, p.guest, SHA2(CONCAT(p.event_id, ':', p.actor), 256) AS participant_key, "
                        + "COALESCE(a.attendance, 'UNMARKED') AS status FROM group_event_participant p "
                        + "LEFT JOIN group_event_checkin a ON a.event_id = p.event_id AND a.actor = p.actor"
                        + MemberNames.join("m", "p.actor")
                        + "WHERE p.event_id = ? AND (? OR p.actor = ?) ORDER BY p.guest, member_name, p.actor",
                (row, index) -> new CheckIn(row.getString("participant_key"), row.getString("member_name")
                        + (row.getBoolean("guest") ? " (게스트)" : ""), CheckInStatus.valueOf(row.getString("status"))),
                eventId, owner, actor);
    }

    public Optional<String> checkInActor(long eventId, String key) {
        return jdbc.query("SELECT DISTINCT actor FROM group_event_participant WHERE event_id = ? "
                        + "AND SHA2(CONCAT(event_id, ':', actor), 256) = ?",
                (row, index) -> row.getString(1), eventId, key).stream().findFirst();
    }

    public void saveCheckIn(long eventId, String actor, CheckInStatus status) {
        if (status == CheckInStatus.UNMARKED) {
            jdbc.update("DELETE FROM group_event_checkin WHERE event_id = ? AND actor = ?", eventId, actor);
        } else {
            jdbc.update("INSERT INTO group_event_checkin (event_id, actor, attendance) VALUES (?, ?, ?) AS changes "
                    + "ON DUPLICATE KEY UPDATE attendance = changes.attendance", eventId, actor, status.name());
        }
    }

    private RowMapper<Event> eventMapper(boolean roster) {
        return (row, index) -> {
            long id = row.getLong("id");
            Event event = new Event(id, row.getString("title"),
                    row.getObject("starts_at_utc", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                    row.getObject("deadline", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                    row.getString("venue"), EventType.valueOf(row.getString("event_type")),
                    row.getObject("capacity", Integer.class), row.getInt("attendees"), row.getInt("fee"),
                    row.getBoolean("attending"), row.getBoolean("guest"), row.getBoolean("cancelled"),
                    row.getObject("guest_post", Long.class), roster ? roster(id) : List.of());
            event.venueInfo = VenueInfoStorage.read(row.getString("venue_info"));
            event.waitlist = row.getInt("waitlist");
            event.waitingPosition = row.getInt("waiting_position");
            LocalDateTime end = row.getObject("ends_at_utc", LocalDateTime.class);
            event.endsAt = end == null ? null : end.toInstant(ZoneOffset.UTC).toString();
            return event;
        };
    }

    private List<String> roster(long eventId) {
        return jdbc.query("SELECT p.guest, " + MemberNames.name("m") + " AS member_name FROM group_event_participant p"
                        + MemberNames.join("m", "p.actor") + "WHERE p.event_id = ? ORDER BY p.guest, member_name, p.actor",
                (row, index) -> row.getString("member_name") + (row.getBoolean("guest") ? " (게스트)" : ""),
                eventId);
    }

    public List<Event> events(long clubId, String actor) {
        return jdbc.query(EVENTS + " WHERE e.club_id = ? ORDER BY e.starts_at_utc, e.id", eventMapper(true),
                actor, actor, actor, clubId);
    }

    public Optional<Event> event(long clubId, long eventId, String actor) {
        return jdbc.query(EVENTS + " WHERE e.club_id = ? AND e.id = ?", eventMapper(false), actor, actor, actor, clubId, eventId)
                .stream().findFirst();
    }

    public List<MyEvent> myEvents(String actor) {
        return jdbc.query(EVENTS + " WHERE EXISTS (SELECT 1 FROM group_event_participant p "
                        + "WHERE p.event_id = e.id AND p.actor = ?) OR c.owner = ? "
                        + "ORDER BY e.starts_at_utc DESC, e.id DESC",
                (row, index) -> new MyEvent(row.getLong("club_id"), row.getString("club_name"),
                        eventMapper(false).mapRow(row, index)), actor, actor, actor, actor, actor);
    }

    public void cancelEvent(Event event) {
        jdbc.update("INSERT INTO group_club_event_rules (event_id, event_type, deadline_utc, capacity, fee, cancelled) "
                        + "VALUES (?, ?, ?, ?, ?, TRUE) ON DUPLICATE KEY UPDATE cancelled = TRUE",
                event.id, event.type.name(), LocalDateTime.ofInstant(Instant.parse(event.deadline), ZoneOffset.UTC),
                event.capacity == null ? Math.max(999, event.attendees) : event.capacity, event.fee);
        jdbc.update("DELETE FROM group_event_waitlist WHERE event_id = ?", event.id);
    }

    public void joinWaitlist(long eventId, String actor) {
        jdbc.update("INSERT INTO group_event_waitlist (event_id, actor, created_at) VALUES (?, ?, UTC_TIMESTAMP(3))", eventId, actor);
    }

    public void leaveWaitlist(long eventId, String actor) {
        jdbc.update("DELETE FROM group_event_waitlist WHERE event_id = ? AND actor = ?", eventId, actor);
    }

    /** The people who waited longest, in order. */
    public List<String> waiting(long eventId, int limit) {
        return jdbc.query("SELECT actor FROM group_event_waitlist WHERE event_id = ? ORDER BY id LIMIT ?",
                (row, index) -> row.getString(1), eventId, limit);
    }

    public List<Long> waitedEvents(long clubId) {
        return jdbc.query("SELECT DISTINCT w.event_id FROM group_event_waitlist w JOIN group_club_event e ON e.id = w.event_id "
                        + "WHERE e.club_id = ? AND e.starts_at_utc > UTC_TIMESTAMP(3) ORDER BY w.event_id",
                (row, index) -> row.getLong(1), clubId);
    }

    public void setAttendance(long eventId, String actor, boolean attending) {
        if (attending) {
            jdbc.update("INSERT INTO group_club_attendance (event_id, actor) VALUES (?, ?)", eventId, actor);
        } else {
            jdbc.update("DELETE FROM group_club_attendance WHERE event_id = ? AND actor = ?", eventId, actor);
        }
    }
}
