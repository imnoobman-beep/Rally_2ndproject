package com.rally.warmup.dao;

import com.rally.warmup.dto.WarmupDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public class WarmupDao {
    private final JdbcTemplate jdbc;

    public WarmupDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<WarmupDto> findAll() {
        return jdbc.query("SELECT id, title FROM warmup_item ORDER BY id DESC",
                (row, index) -> new WarmupDto(row.getLong("id"), row.getString("title")));
    }
}
