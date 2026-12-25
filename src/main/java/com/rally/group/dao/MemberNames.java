package com.rally.group.dao;

/** SQL fragments that turn a stored actor ("user:{id}") into the name shown to other people. Login IDs stay private. */
final class MemberNames {
    private MemberNames() {
    }

    static String join(String member, String actorColumn) {
        return " LEFT JOIN member " + member + " ON " + actorColumn + " LIKE 'user:%' "
                + "AND CONVERT(" + member + ".id USING utf8mb4) COLLATE utf8mb4_bin = SUBSTRING(" + actorColumn + ", 6) COLLATE utf8mb4_bin ";
    }

    /** Tells people with the same name apart without revealing the whole login ID. */
    static String withHint(String name, String actor) {
        String id = actor.substring(actor.indexOf(':') + 1);
        return name + " (" + id.substring(0, Math.min(2, id.length())) + "***" + id.substring(Math.max(0, id.length() - 1)) + ")";
    }

    static String name(String member) {
        return "COALESCE(NULLIF(TRIM(" + member + ".nickname), ''), NULLIF(TRIM(" + member + ".name), ''), '이전 회원')";
    }
}
