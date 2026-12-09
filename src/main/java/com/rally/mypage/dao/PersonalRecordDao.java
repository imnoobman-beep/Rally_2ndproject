package com.rally.mypage.dao;

import com.rally.mypage.dto.PersonalRecordDto;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public class PersonalRecordDao {
    private final JdbcTemplate jdbc;

    public PersonalRecordDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<PersonalRecordDto> findAll() {
        return jdbc.query("SELECT id, title FROM personal_record ORDER BY id DESC",
                (row, index) -> new PersonalRecordDto(row.getLong("id"), row.getString("title")));
    }
}
