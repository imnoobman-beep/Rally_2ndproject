package com.rally.group.dao;

import com.rally.group.dto.GroupDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public class GroupDao {
    private final JdbcTemplate jdbc;

    public GroupDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<GroupDto> findAll() {
        return jdbc.query("SELECT id, title FROM group_post ORDER BY id DESC",
                (row, index) -> new GroupDto(row.getLong("id"), row.getString("title")));
    }

    public void insert(String title) {
        jdbc.update("INSERT INTO group_post (title) VALUES (?)", title);
    }
}
