package com.rally.group.proximity.dao;

import com.rally.group.dao.MemberNames;
import com.rally.group.dto.ActivityHistory.Companion;
import com.rally.group.proximity.dto.ClubProximity.Activity;
import com.rally.group.proximity.dto.ClubProximity.ObservationCounts;
import com.rally.group.proximity.dto.ClubProximity.Peer;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

@Repository
public class ClubProximityDao {
    public static final class LeaseRow {
        public final String token, actor;
        public final long clubId, issuedAtMs, expiresAtMs;
        public final Long stoppedAtMs;
        public LeaseRow(String token, long clubId, String actor, long issuedAtMs,
                long expiresAtMs, Long stoppedAtMs) {
            this.token = token;
            this.clubId = clubId;
            this.actor = actor;
            this.issuedAtMs = issuedAtMs;
            this.expiresAtMs = expiresAtMs;
            this.stoppedAtMs = stoppedAtMs;
        }
        public long activeUntil() {
            return stoppedAtMs == null ? expiresAtMs : Math.min(stoppedAtMs, expiresAtMs);
        }
        public boolean active(long now) {
            return issuedAtMs <= now && now < activeUntil();
        }
    }

    public static final class ObservationRow {
        public final long id, startedAtMs, endedAtMs;
        public ObservationRow(long id, long startedAtMs, long endedAtMs) {
            this.id = id;
            this.startedAtMs = startedAtMs;
            this.endedAtMs = endedAtMs;
        }
    }

    /** One interval two members recorded in both directions. */
    public static final class JointRow {
        public long clubId, startedAtMs, endedAtMs;
        public String clubName, actor, key, name, level;

        /** The Korean calendar day on which it started. */
        public long day() {
            return Math.floorDiv(startedAtMs + 32_400_000L, 86_400_000L);
        }

        /** The same record cut to a period it overlaps. */
        public JointRow within(long fromMs, long toMs) {
            JointRow part = new JointRow();
            part.clubId = clubId;
            part.clubName = clubName;
            part.actor = actor;
            part.key = key;
            part.name = name;
            part.level = level;
            part.startedAtMs = Math.max(startedAtMs, fromMs);
            part.endedAtMs = Math.min(endedAtMs, toMs);
            return part;
        }
    }

    private static final RowMapper<LeaseRow> LEASE = (row, index) -> new LeaseRow(
            row.getString("token"), row.getLong("club_id"), row.getString("actor"),
            row.getLong("issued_at_ms"), row.getLong("expires_at_ms"),
            row.getObject("stopped_at_ms", Long.class));
    private static final RowMapper<ObservationRow> OBS = (row, index) -> new ObservationRow(
            row.getLong("id"), row.getLong("started_at_ms"), row.getLong("ended_at_ms"));

    private final JdbcTemplate jdbc;
    public ClubProximityDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public Optional<LeaseRow> lease(String token) {
        return jdbc.query("SELECT * FROM group_proximity_lease WHERE token = ?", LEASE, token)
                .stream().findFirst();
    }

    public void stopActive(long clubId, String actor, long now) {
        jdbc.update("UPDATE group_proximity_lease SET stopped_at_ms = GREATEST(issued_at_ms, ?) "
                + "WHERE club_id = ? AND actor = ? AND stopped_at_ms IS NULL AND expires_at_ms > ?",
                now, clubId, actor, now);
    }

    public void insertLease(LeaseRow row) {
        jdbc.update("INSERT INTO group_proximity_lease "
                + "(token, club_id, actor, issued_at_ms, expires_at_ms) VALUES (?, ?, ?, ?, ?)",
                row.token, row.clubId, row.actor, row.issuedAtMs, row.expiresAtMs);
    }

    public void stop(String token, long now) {
        jdbc.update("UPDATE group_proximity_lease SET stopped_at_ms = GREATEST(issued_at_ms, LEAST(expires_at_ms, ?)) "
                + "WHERE token = ? AND stopped_at_ms IS NULL", now, token);
    }

    public ObservationRow saveObservation(long clubId, String own, String peer, long start, long end) {
        jdbc.update("INSERT INTO group_proximity_observation "
                + "(club_id, observer_token, peer_token, started_at_ms, ended_at_ms) VALUES (?, ?, ?, ?, ?) "
                + "ON DUPLICATE KEY UPDATE id = id", clubId, own, peer, start, end);
        return jdbc.queryForObject("SELECT id, started_at_ms, ended_at_ms FROM group_proximity_observation "
                + "WHERE observer_token = ? AND peer_token = ? AND started_at_ms = ? AND ended_at_ms = ?",
                OBS, own, peer, start, end);
    }

    public Optional<ObservationRow> existingObservation(String own, String peer, long start, long end) {
        return jdbc.query("SELECT id, started_at_ms, ended_at_ms FROM group_proximity_observation "
                + "WHERE observer_token = ? AND peer_token = ? AND started_at_ms = ? AND ended_at_ms = ?",
                OBS, own, peer, start, end).stream().findFirst();
    }

    // A tracker emits disjoint intervals per direction. Exact retries are handled
    // separately; a changed timestamp must not create a second overlapping event.
    public boolean overlapsObservation(long clubId, String own, String peer, long start, long end) {
        return !jdbc.query("SELECT id FROM group_proximity_observation "
                + "WHERE club_id = ? AND observer_token = ? AND peer_token = ? "
                + "AND started_at_ms < ? AND ended_at_ms > ? LIMIT 1",
                (row, index) -> row.getLong(1), clubId, own, peer, end, start).isEmpty();
    }

    public boolean matched(long observationId) {
        return !jdbc.query("SELECT id FROM group_proximity_activity "
                + "WHERE observation_a = ? OR observation_b = ?", (row, index) -> row.getLong(1),
                observationId, observationId).isEmpty();
    }

    public List<ObservationRow> reverseAll(long clubId, String own, String peer, ObservationRow current) {
        return jdbc.query("SELECT o.id, o.started_at_ms, o.ended_at_ms FROM group_proximity_observation o "
                + "WHERE o.club_id = ? AND o.observer_token = ? AND o.peer_token = ? "
                + "AND LEAST(o.ended_at_ms, ?) - GREATEST(o.started_at_ms, ?) >= 10000 "
                + "ORDER BY o.started_at_ms, o.id",
                OBS, clubId, peer, own, current.endedAtMs, current.startedAtMs);
    }

    public void insertActivity(long clubId, long first, long second, long start, long end) {
        jdbc.update("INSERT INTO group_proximity_activity "
                + "(club_id, observation_a, observation_b, started_at_ms, ended_at_ms) VALUES (?, ?, ?, ?, ?) "
                + "ON DUPLICATE KEY UPDATE id = id",
                clubId, Math.min(first, second), Math.max(first, second), start, end);
    }

    private static final String HISTORY = "SELECT h.id, h.started_at_ms, h.ended_at_ms, "
                + "SHA2(h.peer_actor, 256) AS peer_key, "
                + "COALESCE(NULLIF(TRIM(m.nickname), ''), NULLIF(TRIM(m.name), ''), '이전 회원') AS peer_name "
                + "FROM (SELECT a.id, a.started_at_ms, a.ended_at_ms, "
                + "CASE WHEN own.actor = ? THEN peer.actor ELSE own.actor END AS peer_actor "
                + "FROM group_proximity_activity a "
                + "JOIN group_proximity_observation o ON o.id = a.observation_a "
                + "JOIN group_proximity_lease own ON own.token = o.observer_token "
                + "JOIN group_proximity_lease peer ON peer.token = o.peer_token "
                + "WHERE a.club_id = ? AND (own.actor = ? OR peer.actor = ?)) h "
                + "LEFT JOIN member m ON h.peer_actor LIKE 'user:%' "
                + "AND CONVERT(m.id USING utf8mb4) COLLATE utf8mb4_bin = SUBSTRING(h.peer_actor, 6) COLLATE utf8mb4_bin ";
    private static final RowMapper<Activity> ACTIVITY = (row, index) -> new Activity(row.getLong("id"),
            row.getString("peer_key"), row.getString("peer_name"), row.getLong("started_at_ms"), row.getLong("ended_at_ms"));

    public List<Activity> history(long clubId, String actor) {
        return jdbc.query(HISTORY + "ORDER BY h.ended_at_ms DESC, h.id DESC LIMIT 100", ACTIVITY,
                actor, clubId, actor, actor);
    }

    public List<Activity> history(long clubId, String actor, long fromMs, long toMs) {
        return jdbc.query(HISTORY + "WHERE h.started_at_ms < ? AND h.ended_at_ms > ? "
                + "ORDER BY h.ended_at_ms DESC, h.id DESC", ACTIVITY,
                actor, clubId, actor, actor, toMs, fromMs);
    }

    // Count each submitted observation once even if it matched several reverse intervals.
    public ObservationCounts observationCounts(long clubId, String actor, long fromMs, long toMs) {
        return jdbc.queryForObject("SELECT COUNT(*) AS total, COALESCE(SUM(CASE WHEN EXISTS ("
                + "SELECT 1 FROM group_proximity_activity a WHERE a.observation_a = o.id OR a.observation_b = o.id"
                + ") THEN 1 ELSE 0 END), 0) AS matched "
                + "FROM group_proximity_observation o JOIN group_proximity_lease l ON l.token = o.observer_token "
                + "WHERE o.club_id = ? AND l.actor = ? AND o.started_at_ms < ? AND o.ended_at_ms > ?",
                (rs, i) -> new ObservationCounts(rs.getLong("matched"), rs.getLong("total") - rs.getLong("matched")),
                clubId, actor, toMs, fromMs);
    }

    private static final String PEERS = "SELECT a.club_id, c.name AS club_name, a.started_at_ms, a.ended_at_ms, "
                + "CASE WHEN own.actor = ? THEN peer.actor ELSE own.actor END AS peer_actor "
                + "FROM group_proximity_activity a "
                + "JOIN group_proximity_observation o ON o.id = a.observation_a "
                + "JOIN group_proximity_lease own ON own.token = o.observer_token "
                + "JOIN group_proximity_lease peer ON peer.token = o.peer_token "
                + "JOIN group_club c ON c.id = a.club_id "
                + "WHERE (own.actor = ? OR peer.actor = ?) AND (c.owner = ? OR EXISTS (SELECT 1 FROM group_club_member m "
                + "WHERE m.club_id = c.id AND m.actor = ? AND m.status = 'MEMBER'))";

    /** Everyone recorded near this member in both directions while the activity ran, in one club if it has one. */
    public java.util.Set<String> peers(String actor, Long clubId, long fromMs, long toMs) {
        return new java.util.HashSet<>(jdbc.query("SELECT DISTINCT h.peer_actor FROM (" + PEERS + ") h "
                + "WHERE h.started_at_ms < ? AND h.ended_at_ms > ? AND (? IS NULL OR h.club_id = ?)",
                (row, index) -> row.getString(1),
                actor, actor, actor, actor, actor, toMs, fromMs, clubId, clubId));
    }

    /** Everything recorded with this member, oldest first, in clubs they still belong to. */
    public List<JointRow> joint(String actor) {
        return joint(actor, null);
    }

    private List<JointRow> joint(String actor, String peer) {
        List<Object> values = new ArrayList<>(java.util.Collections.nCopies(5, actor));
        if (peer != null) values.add(peer);
        return jdbc.query("SELECT h.*, SHA2(h.peer_actor, 256) AS peer_key, " + MemberNames.name("m") + " AS peer_name, "
                + MemberNames.levelColumns("m") + " FROM (" + PEERS + ") h" + MemberNames.join("m", "h.peer_actor")
                + (peer == null ? "" : "WHERE h.peer_actor = ? ") + "ORDER BY h.started_at_ms, h.ended_at_ms",
                (row, index) -> {
                    JointRow joint = new JointRow();
                    joint.clubId = row.getLong("club_id");
                    joint.clubName = row.getString("club_name");
                    joint.actor = row.getString("peer_actor");
                    joint.key = row.getString("peer_key");
                    joint.name = row.getString("peer_name");
                    joint.level = MemberNames.level(row);
                    joint.startedAtMs = row.getLong("started_at_ms");
                    joint.endedAtMs = row.getLong("ended_at_ms");
                    return joint;
                }, values.toArray());
    }

    /** Time covered by the rows, which are ordered by their start. Overlaps are counted once. */
    public static long covered(List<JointRow> rows) {
        long total = 0, end = Long.MIN_VALUE;
        for (JointRow row : rows) {
            total += Math.max(0, row.endedAtMs - Math.max(row.startedAtMs, end));
            end = Math.max(end, row.endedAtMs);
        }
        return total;
    }

    /** Companions by actor, the most frequent and recent first. */
    public Map<String, Companion> companions(String actor) {
        return companions(joint(actor));
    }

    public static Map<String, Companion> companions(List<JointRow> rows) {
        Map<String, List<JointRow>> grouped = rows.stream()
                .collect(Collectors.groupingBy(row -> row.actor, LinkedHashMap::new, Collectors.toList()));
        Map<String, Companion> companions = new LinkedHashMap<>();
        grouped.entrySet().stream().map(entry -> Map.entry(entry.getKey(), companion(entry.getValue())))
                .sorted(Comparator.<Map.Entry<String, Companion>>comparingInt(entry -> -entry.getValue().days)
                        .thenComparingLong(entry -> -entry.getValue().lastAtMs))
                .forEach(entry -> companions.put(entry.getKey(), entry.getValue()));
        return companions;
    }

    private static Companion companion(List<JointRow> rows) {
        JointRow last = rows.get(rows.size() - 1);
        Companion companion = new Companion();
        companion.key = last.key;
        companion.name = last.name;
        companion.level = last.level;
        companion.days = (int) rows.stream().mapToLong(JointRow::day).distinct().count();
        companion.totalMs = covered(rows);
        companion.lastAtMs = rows.stream().mapToLong(row -> row.endedAtMs).max().orElse(0);
        companion.clubs = rows.stream().map(row -> row.clubName).distinct().collect(Collectors.toList());
        return companion;
    }

    /** Who a recognised member is, for someone who has just been checked to share the club. */
    public Peer peer(String actor, String peerActor) {
        Peer peer = jdbc.queryForObject("SELECT SHA2(a.actor, 256) AS peer_key, " + MemberNames.name("m") + " AS peer_name, "
                + MemberNames.levelColumns("m") + " FROM (SELECT CONVERT(? USING utf8mb4) COLLATE utf8mb4_bin AS actor) a"
                + MemberNames.join("m", "a.actor"), (row, index) -> {
                    Peer found = new Peer();
                    found.key = row.getString("peer_key");
                    found.name = row.getString("peer_name");
                    found.level = MemberNames.level(row);
                    return found;
                }, peerActor);
        Companion companion = companions(joint(actor, peerActor)).get(peerActor);
        if (companion != null) {
            peer.days = companion.days;
            peer.totalMs = companion.totalMs;
            peer.lastAtMs = companion.lastAtMs;
        }
        return peer;
    }
}
