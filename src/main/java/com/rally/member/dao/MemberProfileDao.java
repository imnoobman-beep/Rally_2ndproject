package com.rally.member.dao;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class MemberProfileDao {
    private final JdbcTemplate template;

    public MemberProfileDao(JdbcTemplate template) {
        this.template = template;
    }

    // 허용한 컬럼만 사용합니다. 비밀번호/권한/가입일 등은 수정하지 않습니다.
    private static final Map<String, String> COLUMNS = Map.of(
        "name", "name", "nickname", "nickname", "email", "email",
        "address", "address", "birthDate", "birth_date",
        "interests", "interests", "intro", "intro"
    );

    // 기존 LOCAL 회원의 인증 방식에 맞추고, 비밀번호는 응답하지 않습니다.
    public Map<String, Object> findAuthenticated(String id, String pw) {
        String sql = "SELECT id, name, nickname, email, address, birth_date, interests, intro "
                   + "FROM member WHERE id = ? AND CAST(pw AS BINARY) = CAST(? AS BINARY) "
                   + "AND provider = 'LOCAL' FOR UPDATE";
        List<Map<String, Object>> rows = template.query(sql, (rs, rowNum) -> {
            Map<String, Object> user = new LinkedHashMap<>();
            user.put("id", rs.getString("id"));
            for (Map.Entry<String, String> field : COLUMNS.entrySet()) {
                user.put(field.getKey(), rs.getString(field.getValue()));
            }
            return user;
        }, id, pw);
        return rows.isEmpty() ? null : rows.get(0);
    }

    public void update(String id, Map<String, String> changes) {
        List<String> assignments = new ArrayList<>();
        List<Object> args = new ArrayList<>();
        for (Map.Entry<String, String> field : changes.entrySet()) {
            String column = COLUMNS.get(field.getKey());
            if (column == null) throw new IllegalArgumentException("수정할 수 없는 항목입니다.");
            assignments.add(column + " = ?");
            args.add(field.getValue());
        }
        if (assignments.isEmpty()) return;
        args.add(id);
        template.update("UPDATE member SET " + String.join(", ", assignments) + " WHERE id = ?", args.toArray());
    }
}
