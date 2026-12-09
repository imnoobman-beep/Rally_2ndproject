package com.rally.match.dao;

import com.rally.match.dto.MatchDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public class MatchDao {
    private final JdbcTemplate jdbc;

    public MatchDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<MatchDto> findAll() {
        return jdbc.query("SELECT id, title FROM match_entry ORDER BY id DESC",
                (row, index) -> new MatchDto(row.getLong("id"), row.getString("title")));
    }
}
