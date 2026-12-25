package com.rally.group.dao;

import com.rally.group.dto.MemberLevel;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class MemberLevelDao {
    private final JdbcTemplate jdbc;

    public MemberLevelDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public Optional<MemberLevel> find(String memberId) {
        return jdbc.query("SELECT local_grade, national_grade, playing_since FROM member WHERE id = ?", (row, index) -> {
            MemberLevel level = new MemberLevel();
            level.localGrade = row.getString("local_grade");
            level.nationalGrade = row.getString("national_grade");
            level.playingSince = row.getObject("playing_since", Integer.class);
            return level;
        }, memberId).stream().findFirst();
    }

    public void save(String memberId, MemberLevel level) {
        jdbc.update("UPDATE member SET local_grade = ?, national_grade = ?, playing_since = ? WHERE id = ?",
                level.localGrade, level.nationalGrade, level.playingSince, memberId);
    }
}
