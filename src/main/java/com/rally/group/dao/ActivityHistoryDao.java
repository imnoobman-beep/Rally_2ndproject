package com.rally.group.dao;

import com.rally.group.dto.ActivityHistory.*;
import com.rally.group.dto.ClubCommunity.CheckInStatus;
import com.rally.group.dto.RecruitmentDto.Type;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class ActivityHistoryDao {
    private static final String PAST_EVENTS = "FROM group_event_participant p JOIN group_club_event e ON e.id = p.event_id "
            + "LEFT JOIN group_club_event_rules r ON r.event_id = e.id "
            + "LEFT JOIN group_event_checkin k ON k.event_id = p.event_id AND k.actor = p.actor "
            + "JOIN group_club c ON c.id = e.club_id "
            + "WHERE p.actor = ? AND COALESCE(r.cancelled, FALSE) = FALSE AND COALESCE(e.ends_at_utc, e.starts_at_utc) <= UTC_TIMESTAMP(3) ";
    private final JdbcTemplate jdbc;

    public ActivityHistoryDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Current clubs, plus former ones with past events. */
    public List<Club> clubs(String actor) {
        return jdbc.query("SELECT c.id, c.name, c.owner = ? AS owner, COALESCE(m.staff, FALSE) AS staff, "
                        + "c.closed_at IS NOT NULL AS closed, COALESCE(h.events, 0) AS events, COALESCE(h.present, 0) AS present "
                        + "FROM group_club c LEFT JOIN group_club_member m ON m.club_id = c.id AND m.actor = ? AND m.status = 'MEMBER' "
                        + "LEFT JOIN (SELECT e.club_id, COUNT(*) AS events, SUM(COALESCE(k.attendance, '') = 'PRESENT') AS present "
                        + PAST_EVENTS + "AND NOT p.guest GROUP BY e.club_id) h ON h.club_id = c.id "
                        + "WHERE c.owner = ? OR m.id IS NOT NULL OR h.events IS NOT NULL ORDER BY c.name, c.id",
                (row, index) -> {
                    Club club = new Club();
                    club.id = row.getLong("id");
                    club.name = row.getString("name");
                    club.owner = row.getBoolean("owner");
                    club.staff = row.getBoolean("staff");
                    club.closed = row.getBoolean("closed");
                    club.events = row.getInt("events");
                    club.present = row.getInt("present");
                    return club;
                }, actor, actor, actor, actor);
    }

    public List<Event> events(String actor) {
        return jdbc.query("SELECT e.id, e.club_id, c.name AS club_name, e.title, e.starts_at_utc, p.guest, "
                        + "COALESCE(k.attendance, 'UNMARKED') AS attendance " + PAST_EVENTS + "ORDER BY e.starts_at_utc DESC, e.id DESC",
                (row, index) -> {
                    Event event = new Event();
                    event.id = row.getLong("id");
                    event.clubId = row.getLong("club_id");
                    event.clubName = row.getString("club_name");
                    event.title = row.getString("title");
                    event.startsAt = instant(row.getObject("starts_at_utc", LocalDateTime.class));
                    event.guest = row.getBoolean("guest");
                    event.checkIn = CheckInStatus.valueOf(row.getString("attendance"));
                    return event;
                }, actor);
    }

    /** Recruitments with at least two confirmed people, including the viewer. */
    public List<Recruitment> recruitments(String actor) {
        String people = "(SELECT recruitment_id, actor, TRUE AS owner FROM group_recruitment_owner "
                + "UNION ALL SELECT recruitment_id, actor, FALSE FROM group_application WHERE status = 'APPROVED')";
        Map<Long, Recruitment> posts = new LinkedHashMap<>();
        jdbc.query("SELECT p.id, p.title, p.recruitment_type, p.starts_at_utc, mine.owner, " + MemberNames.name("m") + " AS partner "
                        + "FROM " + people + " mine JOIN group_recruitment p ON p.id = mine.recruitment_id "
                        + "JOIN " + people + " other ON other.recruitment_id = p.id AND other.actor <> mine.actor "
                        + "LEFT JOIN group_recruitment_rules r ON r.recruitment_id = p.id "
                        + "LEFT JOIN group_club_event_rules er ON er.event_id = r.event_id" + MemberNames.join("m", "other.actor")
                        + "WHERE mine.actor = ? AND p.recruitment_type <> 'MEMBER' AND COALESCE(r.lifecycle, 'ACTIVE') <> 'CANCELLED' "
                        + "AND COALESCE(er.cancelled, FALSE) = FALSE ORDER BY p.starts_at_utc DESC, p.id DESC, other.owner DESC, partner",
                row -> {
                    Recruitment post = posts.get(row.getLong("id"));
                    if (post == null) {
                        post = new Recruitment();
                        post.id = row.getLong("id");
                        post.title = row.getString("title");
                        post.type = Type.valueOf(row.getString("recruitment_type"));
                        post.startsAt = instant(row.getObject("starts_at_utc", LocalDateTime.class));
                        post.owner = row.getBoolean("owner");
                        post.partners = new ArrayList<>();
                        posts.put(post.id, post);
                    }
                    post.partners.add(row.getString("partner"));
                }, actor);
        return new ArrayList<>(posts.values());
    }

    private static String instant(LocalDateTime utc) {
        return utc.toInstant(ZoneOffset.UTC).toString();
    }
}
