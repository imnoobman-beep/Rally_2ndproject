package com.rally.group.dao;

import com.rally.group.dto.PartnerHome.Preference;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class PartnerPreferenceDao {
    private final JdbcTemplate jdbc;

    public PartnerPreferenceDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public Preference load(String actor) {
        return jdbc.query("SELECT location_hint, game_format, activity_period FROM group_partner_preference WHERE actor = ?",
                (row, index) -> new Preference(row.getString(1), row.getString(2), row.getString(3)), actor)
                .stream().findFirst().orElseGet(() -> new Preference("", "", ""));
    }

    public void save(String actor, Preference preference) {
        jdbc.update("INSERT INTO group_partner_preference (actor, location_hint, game_format, activity_period) "
                + "VALUES (?, ?, ?, ?) AS incoming ON DUPLICATE KEY UPDATE location_hint = incoming.location_hint, "
                + "game_format = incoming.game_format, activity_period = incoming.activity_period",
                actor, preference.location, preference.format, preference.period);
    }
}
