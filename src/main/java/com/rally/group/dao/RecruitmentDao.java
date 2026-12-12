package com.rally.group.dao;

import com.rally.group.dto.RecruitmentDto;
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
    private static final String SELECT = "SELECT id, title, recruitment_type, starts_at_utc, "
            + "location_name, capacity, description FROM group_recruitment";

    private static final RowMapper<RecruitmentDto> ROW_MAPPER = (row, index) -> new RecruitmentDto(
            row.getLong("id"),
            row.getString("title"),
            RecruitmentDto.Type.valueOf(row.getString("recruitment_type")),
            row.getObject("starts_at_utc", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
            row.getString("location_name"),
            row.getInt("capacity"),
            row.getString("description"));

    private final JdbcTemplate jdbc;

    public RecruitmentDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<RecruitmentDto> findAll() {
        return jdbc.query(SELECT + " ORDER BY starts_at_utc ASC, id DESC", ROW_MAPPER);
    }

    public List<RecruitmentDto> findForClub(long clubId) {
        return jdbc.query(SELECT + " WHERE id IN (SELECT recruitment_id FROM group_club_recruitment WHERE club_id = ?)"
                + " ORDER BY starts_at_utc ASC, id DESC", ROW_MAPPER, clubId);
    }

    public Optional<RecruitmentDto> findById(long id) {
        return jdbc.query(SELECT + " WHERE id = ?", ROW_MAPPER, id).stream().findFirst();
    }

    public Optional<RecruitmentDto> lockById(long id) {
        return jdbc.query(SELECT + " WHERE id = ? FOR UPDATE", ROW_MAPPER, id).stream().findFirst();
    }

    public long insert(String title, RecruitmentDto.Type type, LocalDateTime startsAtUtc,
            String location, int capacity, String description) {
        String sql = "INSERT INTO group_recruitment "
                + "(title, recruitment_type, starts_at_utc, location_name, capacity, description) "
                + "VALUES (?, ?, ?, ?, ?, ?)";
        GeneratedKeyHolder keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS);
            statement.setString(1, title);
            statement.setString(2, type.name());
            statement.setObject(3, startsAtUtc);
            statement.setString(4, location);
            statement.setInt(5, capacity);
            statement.setString(6, description);
            return statement;
        }, keyHolder);
        return Objects.requireNonNull(keyHolder.getKey()).longValue();
    }
}
