package com.rally.group.dao;

import com.rally.group.dto.PartnerHome.Match;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.Lifecycle;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class RecruitmentDao {
    private static final String COLUMNS = "p.*, o.actor AS author, " + MemberNames.name("om") + " AS author_name, cr.club_id, c.name AS club_name, r.event_id, "
            + "COALESCE(r.deadline_utc, p.starts_at_utc) AS deadline, COALESCE(r.fee, 0) AS fee, "
            + "COALESCE(r.game_format, '') AS game_format, COALESCE(r.court_status, '') AS court_status, r.minimum_players, "
            + "COALESCE(r.lifecycle, 'ACTIVE') AS lifecycle, COALESCE(er.cancelled, FALSE) AS event_cancelled, "
            + "(SELECT COUNT(*) FROM group_post_applicant a WHERE a.recruitment_id = p.id AND a.status = 'APPROVED') AS approved, "
            + "CASE WHEN er.capacity IS NULL THEN NULL ELSE GREATEST(0, er.capacity - "
            + "(SELECT CAST(COUNT(*) AS SIGNED) FROM group_event_participant ep WHERE ep.event_id = r.event_id)) END AS event_remaining";
    private static final String FROM = " FROM group_recruitment p LEFT JOIN group_recruitment_owner o ON o.recruitment_id = p.id "
            + "LEFT JOIN group_club_recruitment cr ON cr.recruitment_id = p.id "
            + "LEFT JOIN group_club c ON c.id = cr.club_id "
            + "LEFT JOIN group_recruitment_rules r ON r.recruitment_id = p.id "
            + "LEFT JOIN group_club_event_rules er ON er.event_id = r.event_id"
            + MemberNames.join("om", "o.actor");
    private static final String SELECT = "SELECT " + COLUMNS + FROM;
    private static final String LIST_ORDER = " ORDER BY p.starts_at_utc, p.id DESC";
    private static final RowMapper<RecruitmentDto> MAP = (row, index) -> {
        String author = row.getString("author");
        RecruitmentDto post = new RecruitmentDto(row.getLong("id"), row.getString("title"),
                RecruitmentDto.Type.valueOf(row.getString("recruitment_type")),
                row.getObject("starts_at_utc", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                row.getObject("deadline", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                row.getString("location_name"), row.getInt("capacity"), row.getString("description"),
                author == null ? null : row.getString("author_name"), row.getInt("approved"), row.getInt("fee"),
                row.getObject("club_id", Long.class), row.getString("club_name"), row.getObject("event_id", Long.class),
                Lifecycle.valueOf(row.getString("lifecycle")), row.getBoolean("event_cancelled"), row.getObject("event_remaining", Integer.class),
                row.getString("game_format"), row.getString("court_status"), row.getObject("minimum_players", Integer.class));
        post.authorActor = author;
        post.venueInfo = VenueInfoStorage.read(row.getString("venue_info"));
        return post;
    };

    private final JdbcTemplate jdbc;

    public RecruitmentDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** The public list. Owners and applicants still reach past or cancelled posts through their own activity. */
    public List<RecruitmentDto> upcoming() {
        return jdbc.query(SELECT + " WHERE COALESCE(r.lifecycle, 'ACTIVE') IN ('ACTIVE', 'CLOSED') "
                + "AND COALESCE(er.cancelled, FALSE) = FALSE AND p.starts_at_utc > UTC_TIMESTAMP(3)" + LIST_ORDER, MAP);
    }

    public List<RecruitmentDto> availablePartners(String actor) {
        return jdbc.query(SELECT + " WHERE p.recruitment_type = 'PARTNER' AND o.actor <> ? "
                + "AND COALESCE(r.lifecycle, 'ACTIVE') = 'ACTIVE' "
                + "AND COALESCE(r.deadline_utc, p.starts_at_utc) > UTC_TIMESTAMP(3) "
                + "AND NOT EXISTS (SELECT 1 FROM group_application a WHERE a.recruitment_id = p.id "
                + "AND a.actor = ? AND a.status IN ('PENDING', 'APPROVED', 'REJECTED'))" + LIST_ORDER,
                MAP, actor, actor);
    }

    public List<Match> partnerMatches(String actor) {
        return jdbc.query("SELECT " + MemberNames.name("am") + " AS applicant_name, a.actor AS applicant, " + COLUMNS + FROM
                + " JOIN group_application a ON a.recruitment_id = p.id AND a.status = 'APPROVED'"
                + MemberNames.join("am", "a.actor")
                + "WHERE p.recruitment_type = 'PARTNER' AND o.actor IS NOT NULL AND (o.actor = ? OR a.actor = ?) "
                + "AND COALESCE(r.lifecycle, 'ACTIVE') <> 'CANCELLED' ORDER BY p.starts_at_utc DESC, a.id DESC",
                (row, index) -> {
                    boolean author = actor.equals(row.getString("author"));
                    Match match = new Match(MAP.mapRow(row, index), row.getString(author ? "applicant_name" : "author_name"));
                    match.partnerActor = row.getString(author ? "applicant" : "author");
                    return match;
                },
                actor, actor);
    }

    public List<RecruitmentDto> saved(String actor) {
        return jdbc.query(SELECT + " JOIN group_saved_recruitment s ON s.recruitment_id = p.id AND s.actor = ? "
                + "WHERE COALESCE(r.lifecycle, 'ACTIVE') <> 'DELETED'" + LIST_ORDER, MAP, actor);
    }

    public List<RecruitmentDto> findForClub(long clubId) {
        return jdbc.query(SELECT + " WHERE cr.club_id = ? AND COALESCE(r.lifecycle, 'ACTIVE') <> 'DELETED'" + LIST_ORDER, MAP, clubId);
    }

    public Optional<RecruitmentDto> findById(long id) {
        return jdbc.query(SELECT + " WHERE p.id = ?", MAP, id).stream().findFirst();
    }

    // Association is immutable. Read it before opening a transaction and lock the club before the post.
    public Optional<Long> clubId(long id) {
        return jdbc.query("SELECT club_id FROM group_club_recruitment WHERE recruitment_id = ?",
                (row, index) -> row.getLong(1), id).stream().findFirst();
    }

    public boolean lock(long id) {
        return !jdbc.query("SELECT id FROM group_recruitment WHERE id = ? FOR UPDATE",
                (row, index) -> row.getLong(1), id).isEmpty();
    }

    public long insert(RecruitmentDto.CreateRequest data, LocalDateTime startsAt, LocalDateTime deadline) {
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("INSERT INTO group_recruitment "
                    + "(title, recruitment_type, starts_at_utc, location_name, capacity, description, venue_info) VALUES (?, ?, ?, ?, ?, ?, ?)",
                    Statement.RETURN_GENERATED_KEYS);
            statement.setString(1, data.title);
            statement.setString(2, data.type.name());
            statement.setObject(3, startsAt);
            statement.setString(4, data.location);
            statement.setInt(5, data.capacity);
            statement.setString(6, data.description);
            statement.setString(7, VenueInfoStorage.write(data.venueInfo));
            return statement;
        }, keys);
        long id = Objects.requireNonNull(keys.getKey()).longValue();
        if (data.clubId != null) {
            jdbc.update("INSERT INTO group_club_recruitment (recruitment_id, club_id) VALUES (?, ?)", id, data.clubId);
        }
        saveRules(id, data, deadline);
        return id;
    }

    public void editText(long id, String title, String description) {
        jdbc.update("UPDATE group_recruitment SET title = ?, description = ? WHERE id = ?", title, description, id);
    }

    public void editDetails(long id, RecruitmentDto.CreateRequest data, LocalDateTime startsAt, LocalDateTime deadline) {
        jdbc.update("UPDATE group_recruitment SET title = ?, description = ?, starts_at_utc = ?, location_name = ?, capacity = ?, venue_info = ? WHERE id = ?",
                data.title, data.description, startsAt, data.location, data.capacity, VenueInfoStorage.write(data.venueInfo), id);
        saveRules(id, data, deadline);
    }

    private void saveRules(long id, RecruitmentDto.CreateRequest data, LocalDateTime deadline) {
        jdbc.update("INSERT INTO group_recruitment_rules "
                + "(recruitment_id, event_id, deadline_utc, fee, game_format, court_status, minimum_players) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?) AS new_rules ON DUPLICATE KEY UPDATE deadline_utc = new_rules.deadline_utc, "
                + "fee = new_rules.fee, game_format = new_rules.game_format, court_status = new_rules.court_status, "
                + "minimum_players = new_rules.minimum_players",
                id, data.eventId, deadline, data.fee, data.format, data.courtStatus, data.minimum);
    }

    public void changeLifecycle(RecruitmentDto post, Lifecycle lifecycle) {
        jdbc.update("INSERT INTO group_recruitment_rules (recruitment_id, deadline_utc, fee, lifecycle) "
                + "VALUES (?, ?, ?, ?) AS new_rules ON DUPLICATE KEY UPDATE lifecycle = new_rules.lifecycle",
                post.id, LocalDateTime.ofInstant(java.time.Instant.parse(post.deadline), ZoneOffset.UTC),
                post.fee, lifecycle.name());
    }
}
