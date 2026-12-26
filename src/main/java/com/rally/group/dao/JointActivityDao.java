package com.rally.group.dao;

import com.rally.group.dto.JointActivity.Video;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** Reads the matches, events and videos that joint exercise is compared with. It never writes to them. */
@Repository
public class JointActivityDao {
    /** Older matches may lack a participant row for their host. */
    private static final String PLAYERS = "(SELECT match_id, member_id FROM match_participant "
            + "UNION SELECT id, host_id FROM match_entry WHERE host_id IS NOT NULL) ";

    public static final class PlayedMatch {
        public long id;
        public String title, matchDate, matchType, status, host, setScores;
        public int hostScore, otherScore;
        public Long eventId, recruitmentId, clubId;
        public final List<String> others = new ArrayList<>();
    }

    public static final class ClubEvent {
        public long id, clubId;
        public String title;
        public Instant start, end;
        public boolean attending;
    }

    /** A club the viewer belongs to, with everyone else in it. */
    public static final class OwnClub {
        public String name;
        public final Set<String> members = new HashSet<>();
    }

    public static final class OwnVideo {
        public final Video view = new Video();
        public Instant uploadedAt;
    }

    private final JdbcTemplate jdbc;

    public JointActivityDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<PlayedMatch> matches(String actor) {
        Map<Long, PlayedMatch> matches = new LinkedHashMap<>();
        jdbc.query("SELECT m.id, m.title, m.match_date, m.match_type, m.status, m.host_id, m.my_score, m.opponent_score, "
                + "m.set_scores, l.event_id, l.recruitment_id, COALESCE(e.club_id, c.club_id) AS club_id, "
                + "q.member_id AS other FROM match_entry m "
                + "JOIN " + PLAYERS + "p ON p.match_id = m.id LEFT JOIN " + PLAYERS + "q ON q.match_id = m.id "
                + "AND q.member_id <> p.member_id LEFT JOIN group_match_link l ON l.match_id = m.id "
                + "LEFT JOIN group_club_event e ON e.id = l.event_id "
                + "LEFT JOIN group_club_recruitment c ON c.recruitment_id = l.recruitment_id "
                + "WHERE CONCAT('user:', CONVERT(p.member_id USING utf8mb4)) COLLATE utf8mb4_bin = ? "
                + "ORDER BY m.match_date DESC, m.id DESC", row -> {
                    PlayedMatch match = matches.get(row.getLong("id"));
                    if (match == null) {
                        match = new PlayedMatch();
                        match.id = row.getLong("id");
                        match.title = row.getString("title");
                        match.matchDate = row.getString("match_date");
                        match.matchType = row.getString("match_type");
                        match.status = row.getString("status");
                        match.host = "user:" + row.getString("host_id");
                        match.hostScore = row.getInt("my_score");
                        match.otherScore = row.getInt("opponent_score");
                        match.setScores = row.getString("set_scores");
                        match.eventId = row.getObject("event_id", Long.class);
                        match.recruitmentId = row.getObject("recruitment_id", Long.class);
                        match.clubId = row.getObject("club_id", Long.class);
                        matches.put(match.id, match);
                    }
                    if (row.getString("other") != null) match.others.add("user:" + row.getString("other"));
                }, actor);
        return new ArrayList<>(matches.values());
    }

    /** The viewer's clubs by ID. An account's record belongs to no club, so the club comes from who was there. */
    public Map<Long, OwnClub> clubs(String actor) {
        Map<Long, OwnClub> clubs = new HashMap<>();
        jdbc.query("SELECT c.id, c.name, p.actor FROM group_club c "
                + "JOIN (SELECT id AS club_id, owner AS actor FROM group_club "
                + "UNION SELECT club_id, actor FROM group_club_member WHERE status = 'MEMBER') p ON p.club_id = c.id "
                + "WHERE c.owner = ? OR EXISTS (SELECT 1 FROM group_club_member m WHERE m.club_id = c.id AND m.actor = ? AND m.status = 'MEMBER')",
                row -> {
                    OwnClub club = clubs.computeIfAbsent(row.getLong("id"), id -> new OwnClub());
                    club.name = row.getString("name");
                    club.members.add(row.getString("actor"));
                }, actor, actor);
        return clubs;
    }

    /** Events of these clubs that started in the period and were not cancelled. */
    public List<ClubEvent> events(String actor, List<Long> clubs, Instant from, Instant to) {
        if (clubs.isEmpty()) return List.of();
        List<Object> values = new ArrayList<>(List.of(actor, utc(from), utc(to)));
        values.addAll(clubs);
        return jdbc.query("SELECT e.id, e.club_id, e.title, e.starts_at_utc, e.ends_at_utc, EXISTS (SELECT 1 "
                + "FROM group_event_participant p WHERE p.event_id = e.id AND p.actor = ?) AS attending "
                + "FROM group_club_event e LEFT JOIN group_club_event_rules r ON r.event_id = e.id "
                + "WHERE COALESCE(r.cancelled, FALSE) = FALSE AND e.starts_at_utc >= ? AND e.starts_at_utc < ? AND e.club_id IN ("
                + String.join(", ", java.util.Collections.nCopies(clubs.size(), "?")) + ") ORDER BY e.starts_at_utc, e.id",
                (row, index) -> {
                    ClubEvent event = new ClubEvent();
                    event.id = row.getLong("id");
                    event.clubId = row.getLong("club_id");
                    event.title = row.getString("title");
                    event.start = row.getObject("starts_at_utc", LocalDateTime.class).toInstant(ZoneOffset.UTC);
                    LocalDateTime end = row.getObject("ends_at_utc", LocalDateTime.class);
                    event.end = end == null ? event.start.plusSeconds(4 * 3600) : end.toInstant(ZoneOffset.UTC);
                    event.attending = row.getBoolean("attending");
                    return event;
                }, values.toArray());
    }

    /** A failed analysis has nothing to look at later, so it is not suggested. */
    public List<OwnVideo> unlinkedVideos(String loginId) {
        return jdbc.query("SELECT j.title, j.status, j.created_at, "
                + "SUBSTRING_INDEX(SUBSTRING_INDEX(REPLACE(j.video_path, CHAR(92), '/'), '/', -1), '.', 1) AS video_id "
                + "FROM analysis_job j WHERE j.member_id = ? AND j.video_path <> '' AND j.status <> 'FAILED' "
                + "AND j.created_at IS NOT NULL AND NOT EXISTS (SELECT 1 FROM group_analysis_link l WHERE l.analysis_id = j.id) "
                + "ORDER BY j.created_at DESC, j.id DESC", (row, index) -> {
                    OwnVideo video = new OwnVideo();
                    Timestamp created = row.getTimestamp("created_at");
                    video.uploadedAt = created.toInstant();
                    video.view.videoId = row.getString("video_id");
                    video.view.title = row.getString("title");
                    video.view.status = row.getString("status");
                    video.view.uploadedAt = video.uploadedAt.toString();
                    return video;
                }, loginId);
    }

    private static LocalDateTime utc(Instant value) {
        return LocalDateTime.ofInstant(value, ZoneOffset.UTC);
    }
}
