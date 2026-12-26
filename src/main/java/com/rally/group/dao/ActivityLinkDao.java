package com.rally.group.dao;

import com.rally.group.dto.ActivityLinks.*;
import com.rally.group.dto.VenueInfo;
import com.rally.match.dto.VenueReviewDto;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class ActivityLinkDao {
    /** Match tables store the plain login ID, group tables store "user:{id}". */
    private static final String PLAYER = "CONCAT('user:', CONVERT(p.member_id USING utf8mb4)) COLLATE utf8mb4_bin";
    /** Older matches may lack a participant row for their host. */
    private static final String PLAYERS = "(SELECT match_id, member_id FROM match_participant "
            + "UNION SELECT id, host_id FROM match_entry WHERE host_id IS NOT NULL) p";

    public static final class MatchRow {
        public long matchId;
        public Long eventId, recruitmentId, clubId;
        public String host, title, matchDate;
        public boolean createdHere;
    }

    public static final class AnalysisRow {
        public final Analysis view = new Analysis();
        public Long matchId, eventId, recruitmentId;
        public String actor, subject, videoId;
    }

    private static final RowMapper<MatchRow> MATCH = (row, index) -> {
        MatchRow link = new MatchRow();
        link.matchId = row.getLong("match_id");
        link.eventId = row.getObject("event_id", Long.class);
        link.recruitmentId = row.getObject("recruitment_id", Long.class);
        link.clubId = row.getObject("club_id", Long.class);
        link.host = "user:" + row.getString("host_id");
        link.title = row.getString("title");
        link.matchDate = row.getString("match_date");
        link.createdHere = row.getBoolean("created_here");
        return link;
    };
    private static final String MATCHES = "SELECT l.*, m.host_id, m.title, m.match_date, COALESCE(e.club_id, cr.club_id) AS club_id "
            + "FROM group_match_link l JOIN match_entry m ON m.id = l.match_id "
            + "LEFT JOIN group_club_event e ON e.id = l.event_id "
            + "LEFT JOIN group_club_recruitment cr ON cr.recruitment_id = l.recruitment_id ";

    private static final RowMapper<AnalysisRow> ANALYSIS = (row, index) -> {
        AnalysisRow link = new AnalysisRow();
        link.matchId = row.getObject("match_id", Long.class);
        link.eventId = row.getObject("event_id", Long.class);
        link.recruitmentId = row.getObject("recruitment_id", Long.class);
        link.actor = row.getString("actor");
        link.subject = row.getString("subject");
        link.videoId = row.getString("video_id");
        link.view.id = row.getLong("id");
        link.view.title = row.getString("title");
        link.view.status = row.getString("status");
        link.view.uploader = row.getString("uploader_name");
        link.view.subject = row.getString("subject_name");
        link.view.activity = row.getString("activity");
        link.view.shared = row.getBoolean("shared");
        link.view.subjectAgreed = row.getBoolean("subject_agreed");
        return link;
    };
    private static final String ANALYSES = "SELECT l.*, j.title, j.status, COALESCE(m.title, e.title, r.title) AS activity, "
            + "SUBSTRING_INDEX(SUBSTRING_INDEX(REPLACE(j.video_path, CHAR(92), '/'), '/', -1), '.', 1) AS video_id, "
            + MemberNames.name("um") + " AS uploader_name, " + MemberNames.name("sm") + " AS subject_name "
            + "FROM group_analysis_link l JOIN analysis_job j ON j.id = l.analysis_id "
            + "LEFT JOIN match_entry m ON m.id = l.match_id LEFT JOIN group_club_event e ON e.id = l.event_id "
            + "LEFT JOIN group_recruitment r ON r.id = l.recruitment_id"
            + MemberNames.join("um", "l.actor") + MemberNames.join("sm", "l.subject");

    /** One gathering keeps one review per member, so a match review repeating it stays out of the lists. */
    static final String REPEATED_REVIEWS = "SELECT p.id FROM venue_review p JOIN group_match_link l ON l.match_id = p.match_id "
            + "WHERE EXISTS (SELECT 1 FROM group_venue_review g WHERE g.event_id = l.event_id AND g.actor = " + PLAYER + ") "
            + "OR EXISTS (SELECT 1 FROM venue_review o JOIN group_match_link ol ON ol.match_id = o.match_id WHERE o.id < p.id "
            + "AND o.member_id = p.member_id AND (ol.event_id = l.event_id OR ol.recruitment_id = l.recruitment_id))";

    private final JdbcTemplate jdbc;

    public ActivityLinkDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Linked matches this member does not play in. A missing login hides every linked match. */
    public Set<Long> hiddenMatches(String loginId) {
        return new HashSet<>(jdbc.query("SELECT l.match_id FROM group_match_link l WHERE NOT EXISTS "
                + "(SELECT 1 FROM match_participant p WHERE p.match_id = l.match_id AND p.member_id = ?) "
                + "AND NOT EXISTS (SELECT 1 FROM match_entry m WHERE m.id = l.match_id AND m.host_id = ?)",
                (row, index) -> row.getLong(1), loginId, loginId));
    }

    public Optional<MatchRow> match(long matchId) {
        return jdbc.query(MATCHES + "WHERE l.match_id = ?", MATCH, matchId).stream().findFirst();
    }

    public List<MatchRow> matches(Target target, long id) {
        return jdbc.query(MATCHES + "WHERE l." + column(target) + " = ? ORDER BY m.match_date, m.id", MATCH, id);
    }

    /** Matches without a saved score that may have to follow a cancelled activity or participant. */
    public List<MatchRow> unplayed(Long clubId, Long recruitmentId) {
        return jdbc.query(MATCHES + "WHERE m.status = 'SCHEDULED' AND m.score_version = 0 "
                + "AND (e.club_id = ? OR cr.club_id = ? OR l.recruitment_id = ?)", MATCH, clubId, clubId, recruitmentId);
    }

    public List<MatchLink> myMatches(String actor) {
        return jdbc.query("SELECT l.match_id, l.event_id, l.recruitment_id FROM group_match_link l "
                        + "JOIN " + PLAYERS + " ON p.match_id = l.match_id WHERE " + PLAYER + " = ?",
                (row, index) -> new MatchLink(row.getLong("match_id"), row.getObject("event_id", Long.class),
                        row.getObject("recruitment_id", Long.class)), actor);
    }

    public Optional<Long> eventClub(long eventId) {
        return jdbc.query("SELECT club_id FROM group_club_event WHERE id = ?", (row, index) -> row.getLong(1), eventId)
                .stream().findFirst();
    }

    /** Everyone confirmed for the activity, or nobody once it has been cancelled. */
    public List<String> confirmed(Target target, long id) {
        String sql;
        if (target == Target.EVENT) {
            sql = "SELECT DISTINCT p.actor FROM group_event_participant p LEFT JOIN group_club_event_rules r "
                    + "ON r.event_id = p.event_id WHERE p.event_id = ? AND COALESCE(r.cancelled, FALSE) = FALSE";
        } else if (target == Target.RECRUITMENT) {
            sql = "SELECT p.actor FROM (SELECT recruitment_id, actor FROM group_recruitment_owner "
                    + "UNION SELECT recruitment_id, actor FROM group_application WHERE status = 'APPROVED') p "
                    + "LEFT JOIN group_recruitment_rules r ON r.recruitment_id = p.recruitment_id "
                    + "WHERE p.recruitment_id = ? AND COALESCE(r.lifecycle, 'ACTIVE') NOT IN ('CANCELLED', 'DELETED')";
        } else {
            sql = "SELECT " + PLAYER + " FROM " + PLAYERS + " WHERE p.match_id = ?";
        }
        return jdbc.query(sql, (row, index) -> row.getString(1), id);
    }

    /** Names by actor, in name order. */
    public Map<String, Person> people(Target target, long id, List<String> actors, String viewer) {
        Map<String, Person> people = new LinkedHashMap<>();
        if (actors.isEmpty()) return people;
        String rows = String.join(" UNION ALL ", Collections.nCopies(actors.size(),
                "SELECT CONVERT(? USING utf8mb4) COLLATE utf8mb4_bin AS actor"));
        List<Object> values = new ArrayList<>(actors);
        values.add(0, target.name() + ':' + id + ':');
        jdbc.query("SELECT a.actor, SHA2(CONCAT(?, a.actor), 256) AS person_key, " + MemberNames.levelColumns("m") + ", "
                + MemberNames.name("m") + " AS member_name FROM (" + rows + ") a" + MemberNames.join("m", "a.actor")
                + "ORDER BY member_name, a.actor",
                row -> {
                    String actor = row.getString("actor");
                    people.put(actor, new Person(row.getString("person_key"), row.getString("member_name"),
                            MemberNames.level(row), actor.equals(viewer)));
                }, values.toArray());
        return people;
    }

    public long createMatch(NewMatch data, String endTime, String host) {
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("INSERT INTO match_entry (title, match_date, end_time, "
                    + "match_type, location_name, location_address, venue_type, latitude, longitude, status, host_id) "
                    + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'SCHEDULED', ?)", Statement.RETURN_GENERATED_KEYS);
            Object[] values = {data.title, data.matchDate, endTime, data.matchType, data.locationName,
                    data.locationAddress, data.venueType, data.latitude, data.longitude, host};
            for (int index = 0; index < values.length; index++) statement.setObject(index + 1, values[index]);
            return statement;
        }, keys);
        return Objects.requireNonNull(keys.getKey()).longValue();
    }

    public void addPlayer(long matchId, String loginId) {
        jdbc.update("INSERT INTO match_participant (match_id, member_id, status) VALUES (?, ?, 'JOINED')", matchId, loginId);
    }

    /** Holds off public joins until the link is saved. */
    public void lockMatch(long matchId) {
        jdbc.query("SELECT id FROM match_entry WHERE id = ? FOR UPDATE", (row, index) -> row.getLong(1), matchId);
    }

    /** False once a score has been saved, because the record belongs to everyone who played. */
    public boolean removePlayer(long matchId, String loginId) {
        return jdbc.update("DELETE p FROM match_participant p JOIN match_entry m ON m.id = p.match_id "
                + "WHERE p.match_id = ? AND p.member_id = ? AND m.score_version = 0", matchId, loginId) == 1;
    }

    /** False once a score has been saved. */
    public boolean deleteMatch(long matchId) {
        return jdbc.update("DELETE FROM match_entry WHERE id = ? AND score_version = 0", matchId) == 1;
    }

    public void link(long matchId, Target target, long id, String actor, boolean createdHere) {
        jdbc.update("INSERT INTO group_match_link (match_id, " + column(target) + ", actor, created_here, created_at) "
                + "VALUES (?, ?, ?, ?, UTC_TIMESTAMP(3))", matchId, id, actor, createdHere);
    }

    public void unlink(long matchId) {
        jdbc.update("DELETE FROM group_match_link WHERE match_id = ?", matchId);
    }

    public void linkAnalysis(long analysisId, Target target, long id, String actor, String subject) {
        jdbc.update("INSERT INTO group_analysis_link (analysis_id, " + column(target) + ", actor, subject, created_at) "
                + "VALUES (?, ?, ?, ?, UTC_TIMESTAMP(3))", analysisId, id, actor, subject);
    }

    public Optional<AnalysisRow> analysis(long linkId) {
        return jdbc.query(ANALYSES + "WHERE l.id = ?", ANALYSIS, linkId).stream().findFirst();
    }

    public List<AnalysisRow> analyses(Target target, long id) {
        return jdbc.query(ANALYSES + "WHERE l." + column(target) + " = ? ORDER BY l.id DESC", ANALYSIS, id);
    }

    public List<AnalysisRow> myAnalyses(String actor) {
        return jdbc.query(ANALYSES + "WHERE l.actor = ? OR l.subject = ? ORDER BY l.id DESC", ANALYSIS, actor, actor);
    }

    public void shareAnalysis(long linkId, boolean shared) {
        jdbc.update("UPDATE group_analysis_link SET shared = ? WHERE id = ?", shared, linkId);
    }

    public void agreeAnalysis(long linkId, boolean agreed) {
        jdbc.update("UPDATE group_analysis_link SET subject_agreed = ? WHERE id = ?", agreed, linkId);
    }

    public void unlinkAnalysis(long linkId) {
        jdbc.update("DELETE FROM group_analysis_link WHERE id = ?", linkId);
    }

    public boolean hasAnalysis(long matchId) {
        return exists("SELECT 1 FROM group_analysis_link WHERE match_id = ?", matchId);
    }

    /** Linked matches whose gathering this member has reviewed through the event or another match. */
    public Set<Long> reviewedElsewhere(String loginId) {
        return new HashSet<>(jdbc.query("SELECT l.match_id FROM group_match_link l WHERE EXISTS "
                + "(SELECT 1 FROM group_venue_review g WHERE g.event_id = l.event_id AND g.actor = ?) "
                + "OR EXISTS (SELECT 1 FROM venue_review o JOIN group_match_link ol ON ol.match_id = o.match_id "
                + "WHERE o.member_id = ? AND ol.match_id <> l.match_id "
                + "AND (ol.event_id = l.event_id OR ol.recruitment_id = l.recruitment_id))",
                (row, index) -> row.getLong(1), "user:" + loginId, loginId));
    }

    public Set<Long> repeatedReviews() {
        return new HashSet<>(jdbc.query(REPEATED_REVIEWS, (row, index) -> row.getLong(1)));
    }

    /** Club event reviews in the format of the match tab. */
    public List<VenueReviewDto> eventReviews() {
        return jdbc.query("SELECT g.rating, g.content, g.created_at, e.venue_info, " + MemberNames.name("m") + " AS author_name "
                        + "FROM group_venue_review g JOIN group_club_event e ON e.id = g.event_id"
                        + MemberNames.join("m", "g.actor") + "WHERE e.venue_info IS NOT NULL",
                (row, index) -> {
                    VenueInfo place = VenueInfoStorage.read(row.getString("venue_info"));
                    VenueReviewDto review = new VenueReviewDto();
                    review.setAuthorName(row.getString("author_name"));
                    review.setLocationName(place.name);
                    review.setLocationAddress(place.address);
                    review.setVenueType(place.venueType == null || place.venueType.isBlank() ? "체육관" : place.venueType);
                    review.setRating(row.getInt("rating"));
                    review.setContent(row.getString("content"));
                    review.setCreatedAt(row.getObject("created_at", LocalDateTime.class).atZone(ZoneOffset.UTC)
                            .withZoneSameInstant(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")));
                    return review;
                });
    }

    public Optional<VenueReview> myReview(long eventId, String actor) {
        return jdbc.query("SELECT id, rating, content, created_at FROM group_venue_review WHERE event_id = ? AND actor = ?",
                (row, index) -> {
                    VenueReview review = new VenueReview();
                    review.id = row.getLong("id");
                    review.source = VenueReview.Source.EVENT;
                    review.rating = row.getInt("rating");
                    review.content = row.getString("content");
                    review.createdAt = row.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString();
                    review.mine = true;
                    return review;
                }, eventId, actor).stream().findFirst();
    }

    public boolean present(long eventId, String actor) {
        return exists("SELECT 1 FROM group_event_checkin WHERE event_id = ? AND actor = ? AND attendance = 'PRESENT'", eventId, actor);
    }

    /** A match of the same event already carries this member's review of the place. */
    public boolean reviewedByMatch(long eventId, String actor) {
        return exists("SELECT 1 FROM venue_review p JOIN group_match_link l ON l.match_id = p.match_id "
                + "WHERE l.event_id = ? AND " + PLAYER + " = ?", eventId, actor);
    }

    public void addReview(long eventId, String actor, int rating, String content) {
        jdbc.update("INSERT INTO group_venue_review (event_id, actor, rating, content, created_at) "
                + "VALUES (?, ?, ?, ?, UTC_TIMESTAMP(3))", eventId, actor, rating, content);
    }

    public boolean deleteReview(long id, String actor) {
        return jdbc.update("DELETE FROM group_venue_review WHERE id = ? AND actor = ?", id, actor) == 1;
    }

    private boolean exists(String sql, Object... values) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS (" + sql + ")", Boolean.class, values));
    }

    private static String column(Target target) {
        return target == Target.EVENT ? "event_id" : target == Target.RECRUITMENT ? "recruitment_id" : "match_id";
    }
}
