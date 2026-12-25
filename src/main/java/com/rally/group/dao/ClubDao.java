package com.rally.group.dao;

import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.ClubDto;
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
public class ClubDao {
    private static final String SELECT = "SELECT c.id, c.name, c.region, c.venue, c.venue_info, c.schedule_label, c.description, c.closed_at IS NOT NULL AS closed, "
            + "p.weekday_mask, p.activity_period, p.monthly_fee, p.join_terms, "
            + "CASE WHEN c.owner = ? THEN 'OWNER' ELSE COALESCE(m.status, 'NONE') END AS membership, "
            + "1 + (SELECT COUNT(*) FROM group_club_member WHERE club_id = c.id AND status = 'MEMBER') AS member_count, "
            + "(SELECT MIN(e.starts_at_utc) FROM group_club_event e LEFT JOIN group_club_event_rules er ON er.event_id = e.id "
            + "WHERE e.club_id = c.id AND e.starts_at_utc > UTC_TIMESTAMP(3) AND COALESCE(er.cancelled, FALSE) = FALSE) AS next_event, "
            + "EXISTS (SELECT 1 FROM group_club_recruitment cr JOIN group_recruitment r ON r.id = cr.recruitment_id "
            + "JOIN group_recruitment_rules rr ON rr.recruitment_id = r.id "
            + "WHERE cr.club_id = c.id AND r.recruitment_type = 'MEMBER' AND rr.lifecycle = 'ACTIVE' "
            + "AND rr.deadline_utc > UTC_TIMESTAMP(3) AND r.capacity > "
            + "(SELECT COUNT(*) FROM group_post_applicant a WHERE a.recruitment_id = r.id AND a.status = 'APPROVED')) AS recruiting "
            + "FROM group_club c LEFT JOIN group_club_profile p ON p.club_id = c.id "
            + "LEFT JOIN group_club_member m ON m.club_id = c.id AND m.actor = ?";
    private static final RowMapper<ClubDto> MAP = (row, index) -> {
        Membership membership = Membership.valueOf(row.getString("membership"));
        LocalDateTime next = row.getObject("next_event", LocalDateTime.class);
        boolean member = membership == Membership.OWNER || membership == Membership.MEMBER;
        ClubDto club = new ClubDto(row.getLong("id"), row.getString("name"), row.getString("region"), row.getString("venue"),
                row.getString("schedule_label"), row.getString("description"), row.getInt("weekday_mask"),
                Objects.toString(row.getString("activity_period"), ""), row.getObject("monthly_fee", Integer.class),
                Objects.toString(row.getString("join_terms"), ""), row.getInt("member_count"), row.getBoolean("recruiting"),
                membership, next == null || !member ? null : next.toInstant(ZoneOffset.UTC).toString());
        club.venueInfo = VenueInfoStorage.read(row.getString("venue_info"));
        club.closed = row.getBoolean("closed");
        return club;
    };

    private final JdbcTemplate jdbc;

    public ClubDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<ClubDto> search(String actor, String name, String region, int weekday, String period,
            Integer maxFee, boolean recruiting, String sort) {
        String order = "members".equals(sort) ? "member_count DESC, id DESC"
                : "newest".equals(sort) ? "id DESC" : "name, id";
        return jdbc.query("SELECT * FROM (" + SELECT + ") clubs "
                        + "WHERE closed = FALSE AND (LOCATE(?, name) > 0 OR LOCATE(?, venue) > 0 OR LOCATE(?, COALESCE(JSON_UNQUOTE(JSON_EXTRACT(venue_info, '$.address')), '')) > 0 OR ? = '') "
                        + "AND (? = '' OR LOCATE(?, region) > 0) "
                        + "AND (? = 0 OR (weekday_mask & ?) <> 0) AND (? = '' OR activity_period = ?) "
                        + "AND (? IS NULL OR monthly_fee <= ?) AND (? = FALSE OR recruiting) ORDER BY " + order,
                MAP, actor, actor, name, name, name, name, region, region, weekday, weekday, period, period,
                maxFee, maxFee, recruiting);
    }

    public Optional<ClubDto> find(long id, String actor) {
        return jdbc.query(SELECT + " WHERE c.id = ?", MAP, actor, actor, id).stream().findFirst();
    }

    public List<ClubDto> saved(String actor) {
        return jdbc.query(SELECT + " JOIN group_saved_club s ON s.club_id = c.id AND s.actor = ? WHERE c.closed_at IS NULL ORDER BY c.name, c.id",
                MAP, actor, actor, actor);
    }

    public Optional<String> owner(long id) {
        return jdbc.query("SELECT owner FROM group_club WHERE id = ?", (row, index) -> row.getString(1), id)
                .stream().findFirst();
    }

    public boolean closed(long id) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM group_club WHERE id = ? AND closed_at IS NOT NULL)", Boolean.class, id));
    }

    public void close(long id) {
        jdbc.update("UPDATE group_club SET closed_at = UTC_TIMESTAMP(3) WHERE id = ?", id);
    }

    public void changeOwner(long id, String actor) {
        jdbc.update("UPDATE group_club SET owner = ? WHERE id = ?", actor, id);
    }

    public List<ClubDto> mine(String actor, boolean applications) {
        String states = applications ? "('PENDING', 'MEMBER', 'REJECTED', 'CANCELLED')" : "('OWNER', 'MEMBER')";
        return jdbc.query("SELECT * FROM (" + SELECT + ") clubs WHERE membership IN " + states + " ORDER BY closed, name, id",
                MAP, actor, actor);
    }

    public boolean lock(long id) {
        return !jdbc.query("SELECT id FROM group_club WHERE id = ? FOR UPDATE",
                (row, index) -> row.getLong(1), id).isEmpty();
    }

    public long create(String actor, ClubDto.Input data) {
        String sql = "INSERT INTO group_club (owner, name, region, venue, schedule_label, description, venue_info) VALUES (?, ?, ?, ?, ?, ?, ?)";
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS);
            statement.setString(1, actor);
            statement.setString(2, data.name);
            statement.setString(3, data.region);
            statement.setString(4, data.venue);
            statement.setString(5, data.schedule);
            statement.setString(6, data.description);
            statement.setString(7, VenueInfoStorage.write(data.venueInfo));
            return statement;
        }, keys);
        return Objects.requireNonNull(keys.getKey()).longValue();
    }

    public void update(long id, ClubDto.Input data) {
        jdbc.update("UPDATE group_club SET name = ?, region = ?, venue = ?, schedule_label = ?, description = ?, venue_info = ? WHERE id = ?",
                data.name, data.region, data.venue, data.schedule, data.description, VenueInfoStorage.write(data.venueInfo), id);
    }

    public void saveProfile(long id, ClubDto.Input data) {
        jdbc.update("INSERT INTO group_club_profile (club_id, weekday_mask, activity_period, monthly_fee, join_terms) "
                        + "VALUES (?, ?, ?, ?, ?) AS new_profile ON DUPLICATE KEY UPDATE "
                        + "weekday_mask = new_profile.weekday_mask, activity_period = new_profile.activity_period, "
                        + "monthly_fee = new_profile.monthly_fee, join_terms = new_profile.join_terms",
                id, data.weekdayMask, data.activityPeriod, data.monthlyFee, data.joinTerms);
    }
}
