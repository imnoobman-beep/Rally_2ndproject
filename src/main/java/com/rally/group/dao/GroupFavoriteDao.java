package com.rally.group.dao;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class GroupFavoriteDao {
    public enum Target {
        CLUB("group_saved_club", "club_id"), RECRUITMENT("group_saved_recruitment", "recruitment_id");

        final String table, key;

        Target(String table, String key) {
            this.table = table;
            this.key = key;
        }
    }

    private final JdbcTemplate jdbc;

    public GroupFavoriteDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public boolean contains(String actor, Target target, long id) {
        return jdbc.queryForObject("SELECT EXISTS (SELECT 1 FROM " + target.table + " WHERE actor = ? AND "
                + target.key + " = ?)", Boolean.class, actor, id);
    }

    public void save(String actor, Target target, long id, boolean saved) {
        if (saved) {
            jdbc.update("INSERT INTO " + target.table + " (actor, " + target.key + ") VALUES (?, ?) "
                    + "ON DUPLICATE KEY UPDATE actor = " + target.table + ".actor", actor, id);
        } else {
            jdbc.update("DELETE FROM " + target.table + " WHERE actor = ? AND " + target.key + " = ?", actor, id);
        }
    }
}
