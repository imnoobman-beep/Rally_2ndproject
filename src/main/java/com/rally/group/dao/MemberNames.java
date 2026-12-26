package com.rally.group.dao;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Year;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;

/** SQL fragments that turn a stored actor ("user:{id}") into the name shown to other people. Login IDs stay private. */
public final class MemberNames {
    private MemberNames() {
    }

    public static String join(String member, String actorColumn) {
        return " LEFT JOIN member " + member + " ON " + actorColumn + " LIKE 'user:%' "
                + "AND CONVERT(" + member + ".id USING utf8mb4) COLLATE utf8mb4_bin = SUBSTRING(" + actorColumn + ", 6) COLLATE utf8mb4_bin ";
    }

    /** Tells people with the same name apart without revealing the whole login ID. */
    public static String withHint(String name, String actor) {
        String id = actor.substring(actor.indexOf(':') + 1);
        return name + " (" + id.substring(0, Math.min(2, id.length())) + "***" + id.substring(Math.max(0, id.length() - 1)) + ")";
    }

    public static String levelColumns(String member) {
        return member + ".local_grade, " + member + ".national_grade, " + member + ".playing_since";
    }

    /** "지역 C · 전국 D · 구력 3년", or null when the member has not entered anything. */
    public static String level(ResultSet row) throws SQLException {
        List<String> parts = new ArrayList<>();
        String local = row.getString("local_grade"), national = row.getString("national_grade");
        Integer since = row.getObject("playing_since", Integer.class);
        if (local != null) parts.add("지역 " + local);
        if (national != null) parts.add("전국 " + national);
        if (since != null) {
            int years = Year.now(ZoneId.of("Asia/Seoul")).getValue() - since;
            parts.add(years < 1 ? "구력 1년 미만" : "구력 " + years + "년");
        }
        return parts.isEmpty() ? null : String.join(" · ", parts);
    }

    public static String name(String member) {
        return "COALESCE(NULLIF(TRIM(" + member + ".nickname), ''), NULLIF(TRIM(" + member + ".name), ''), '이전 회원')";
    }
}
