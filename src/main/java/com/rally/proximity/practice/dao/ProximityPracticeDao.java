package com.rally.proximity.practice.dao;

import com.rally.proximity.practice.dto.ProximityPracticeSession;
import java.util.List;
import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

@Repository
@Profile("ble-practice")
public class ProximityPracticeDao {
    private static final String SELECT = "SELECT id, observer_id, participant_id, started_at_ms, ended_at_ms "
            + "FROM ble_practice_session";
    private static final RowMapper<ProximityPracticeSession> MAP = (row, index) ->
            new ProximityPracticeSession(row.getLong("id"), row.getInt("observer_id"),
                    row.getInt("participant_id"), row.getLong("started_at_ms"), row.getLong("ended_at_ms"));

    private final JdbcTemplate jdbc;

    public ProximityPracticeDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public ProximityPracticeSession save(int observerId, int participantId, long startedAtMs, long endedAtMs) {
        // 같은 관측을 재전송해도 유니크 키에 의해 한 건만 남긴다.
        jdbc.update("INSERT INTO ble_practice_session (observer_id, participant_id, started_at_ms, ended_at_ms) "
                        + "VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE id = id",
                observerId, participantId, startedAtMs, endedAtMs);

        // 최초 저장과 재전송 모두 동일한 DB 레코드를 반환한다.
        return jdbc.queryForObject(SELECT + " WHERE observer_id = ? AND participant_id = ? "
                        + "AND started_at_ms = ? AND ended_at_ms = ?",
                MAP, observerId, participantId, startedAtMs, endedAtMs);
    }

    public List<ProximityPracticeSession> findByObserver(int observerId) {
        return jdbc.query(SELECT + " WHERE observer_id = ? ORDER BY ended_at_ms DESC, id DESC LIMIT 100",
                MAP, observerId);
    }
}
