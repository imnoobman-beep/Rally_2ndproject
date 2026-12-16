package com.rally.member.service;

import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.Map;
import javax.sql.DataSource;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import com.rally.member.dao.MemberProfileDao;

@Service
public class MemberProfileService {
    private final MemberProfileDao dao;
    private final TransactionTemplate transaction;

    public MemberProfileService(MemberProfileDao dao, DataSource dataSource) {
        this.dao = dao;
        this.transaction = new TransactionTemplate(new DataSourceTransactionManager(dataSource));
    }

    private static final Map<String, Integer> LIMITS = Map.of(
        "name", 50, "nickname", 50, "email", 100, "address", 255,
        "birthDate", 20, "interests", 255, "intro", 2000
    );

    public Map<String, Object> updateProfile(Map<String, String> params) {
        String id = params.get("id");
        String pw = params.get("pw");
        if (id == null || id.isBlank() || id.length() > 50 ||
            pw == null || pw.isBlank() || pw.length() > 100) {
            throw new IllegalArgumentException("아이디와 현재 비밀번호를 확인해 주세요.");
        }

        Map<String, String> changes = new LinkedHashMap<>();
        for (Map.Entry<String, Integer> field : LIMITS.entrySet()) {
            String key = field.getKey();
            if (!params.containsKey(key)) continue;
            String value = params.get(key) == null ? "" : params.get(key).trim();
            if (value.length() > field.getValue()) {
                throw new IllegalArgumentException(key + " 항목의 최대 길이를 초과했습니다.");
            }
            if ("name".equals(key) && value.isEmpty()) {
                throw new IllegalArgumentException("이름을 입력해 주세요.");
            }
            if ("birthDate".equals(key) && !value.isEmpty()) {
                try {
                    LocalDate date = LocalDate.parse(value);
                    if (date.isAfter(LocalDate.now()) || !value.matches("\\d{4}-\\d{2}-\\d{2}")) {
                        throw new IllegalArgumentException("생년월일을 확인해 주세요.");
                    }
                } catch (DateTimeParseException e) {
                    throw new IllegalArgumentException("생년월일은 YYYY-MM-DD 형식으로 선택해 주세요.");
                }
            }
            changes.put(key, value);
        }
        // 비밀번호 확인, 수정, 재조회는 한 트랜잭션으로 처리합니다.
        return transaction.execute(status -> {
            Map<String, Object> user = dao.findAuthenticated(id, pw);
            if (user == null) return null;
            dao.update((String) user.get("id"), changes);
            return dao.findAuthenticated((String) user.get("id"), pw);
        });
    }
}
