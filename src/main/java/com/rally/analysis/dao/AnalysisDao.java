package com.rally.analysis.dao;

import com.rally.analysis.dto.AnalysisDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public class AnalysisDao {
    private final JdbcTemplate jdbc;

    public AnalysisDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<AnalysisDto> findAll() {
        return jdbc.query("SELECT id, title FROM analysis_job ORDER BY id DESC",
                (row, index) -> new AnalysisDto(row.getLong("id"), row.getString("title")));
    }
}
