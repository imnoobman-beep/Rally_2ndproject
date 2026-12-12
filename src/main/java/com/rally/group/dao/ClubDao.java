package com.rally.group.dao;

import com.rally.group.dto.ClubDto;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.util.List;
import java.util.Objects;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

@Repository
public class ClubDao {
    private static final String SELECT = "SELECT id, name, region, venue, schedule_label, description FROM group_club";
    private static final RowMapper<ClubDto> MAP = (row, index) -> new ClubDto(row.getLong("id"),
            row.getString("name"), row.getString("region"), row.getString("venue"),
            row.getString("schedule_label"), row.getString("description"));

    private final JdbcTemplate jdbc;

    public ClubDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<ClubDto> search(String name, String region) {
        return jdbc.query(SELECT + " WHERE (? = '' OR LOCATE(LOWER(?), LOWER(name)) > 0) "
                        + "AND (? = '' OR LOCATE(LOWER(?), LOWER(region)) > 0) ORDER BY name, id",
                MAP, name, name, region, region);
    }

    public Optional<ClubDto> find(long id) {
        return jdbc.query(SELECT + " WHERE id = ?", MAP, id).stream().findFirst();
    }

    public boolean isOwner(long id, String actor) {
        return actor != null && Boolean.TRUE.equals(jdbc.query(
                "SELECT owner FROM group_club WHERE id = ?", (row, index) -> row.getString("owner"), id)
                .stream().findFirst().map(actor::equals).orElse(false));
    }

    public List<ClubDto> mine(String actor) {
        return jdbc.query(SELECT + " WHERE owner = ? OR id IN "
                        + "(SELECT club_id FROM group_club_member WHERE actor = ? AND status = 'MEMBER') ORDER BY name, id",
                MAP, actor, actor);
    }

    public boolean lock(long id) {
        return !jdbc.query("SELECT id FROM group_club WHERE id = ? FOR UPDATE",
                (row, index) -> row.getLong(1), id).isEmpty();
    }

    public ClubDto create(String actor, String name, String region, String venue, String schedule, String description) {
        String sql = "INSERT INTO group_club (owner, name, region, venue, schedule_label, description) "
                + "VALUES (?, ?, ?, ?, ?, ?)";
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS);
            statement.setString(1, actor);
            statement.setString(2, name);
            statement.setString(3, region);
            statement.setString(4, venue);
            statement.setString(5, schedule);
            statement.setString(6, description);
            return statement;
        }, keys);
        return new ClubDto(Objects.requireNonNull(keys.getKey()).longValue(), name, region, venue, schedule, description);
    }

    public void linkRecruitment(long clubId, long postId) {
        jdbc.update("INSERT INTO group_club_recruitment (club_id, recruitment_id) VALUES (?, ?)", clubId, postId);
    }
}
