package com.rally.mypage.dao;

import com.rally.mypage.dto.ProfileDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public class ProfileDao {
    private final JdbcTemplate jdbc;

    public ProfileDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<ProfileDto> findAll() {
        return jdbc.query("SELECT id, title FROM profile_entry ORDER BY id DESC",
                (row, index) -> new ProfileDto(row.getLong("id"), row.getString("title")));
    }
}
