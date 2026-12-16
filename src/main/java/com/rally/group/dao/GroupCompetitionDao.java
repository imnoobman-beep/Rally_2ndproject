package com.rally.group.dao;

import com.rally.group.dto.GroupCompetition.*;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class GroupCompetitionDao {
    private static final String SELECT = "SELECT g.*, host.name AS host_name FROM group_competition g "
            + "JOIN group_club host ON host.id = g.host_club_id";
    private static final String VISIBLE = " EXISTS (SELECT 1 FROM group_competition_club t "
            + "JOIN group_club c ON c.id = t.club_id LEFT JOIN group_club_member m ON m.club_id = c.id AND m.actor = ? "
            + "WHERE t.competition_id = g.id AND (c.owner = ? OR (t.status = 'ACCEPTED' AND m.status = 'MEMBER')))";
    private static final RowMapper<Header> HEADER = (row, index) -> new Header(row.getLong("id"),
            row.getLong("host_club_id"), row.getString("title"), row.getString("host_name"),
            row.getObject("starts_at_utc", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
            row.getString("venue"), Kind.valueOf(row.getString("kind")), State.valueOf(row.getString("state")));

    private final JdbcTemplate jdbc;

    public GroupCompetitionDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<Header> list(String actor) {
        return jdbc.query(SELECT + " WHERE" + VISIBLE + " ORDER BY g.starts_at_utc DESC, g.id DESC", HEADER, actor, actor);
    }

    public Optional<Header> visible(long id, String actor) {
        return jdbc.query(SELECT + " WHERE g.id = ? AND" + VISIBLE, HEADER, id, actor, actor).stream().findFirst();
    }

    public Optional<Header> existing(long clubId, String title, LocalDateTime time) {
        return jdbc.query(SELECT + " WHERE g.host_club_id = ? AND g.title = ? AND g.starts_at_utc = ?",
                HEADER, clubId, title, time).stream().findFirst();
    }

    public boolean lock(long id) {
        return !jdbc.query("SELECT id FROM group_competition WHERE id = ? FOR UPDATE",
                (row, index) -> row.getLong(1), id).isEmpty();
    }

    public long create(Input input, LocalDateTime time) {
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO group_competition (host_club_id, title, kind, starts_at_utc, venue, state) "
                    + "VALUES (?, ?, ?, ?, ?, 'FORMING')", Statement.RETURN_GENERATED_KEYS);
            statement.setLong(1, input.hostClubId);
            statement.setString(2, input.title);
            statement.setString(3, input.kind.name());
            statement.setObject(4, time);
            statement.setString(5, input.venue);
            return statement;
        }, keys);
        return keys.getKey().longValue();
    }

    public List<Team> teams(long id, String actor) {
        return jdbc.query("SELECT c.id, c.name, c.owner = ? AS managed, t.status FROM group_competition_club t "
                        + "JOIN group_club c ON c.id = t.club_id WHERE t.competition_id = ? ORDER BY c.id",
                (row, index) -> new Team(row.getLong("id"), row.getString("name"),
                        Invitation.valueOf(row.getString("status")), row.getBoolean("managed")), actor, id);
    }

    public void addTeam(long id, long club, Invitation status) {
        jdbc.update("INSERT INTO group_competition_club (competition_id, club_id, status) VALUES (?, ?, ?)",
                id, club, status.name());
    }

    public void decide(long id, long club, Invitation status) {
        jdbc.update("UPDATE group_competition_club SET status = ? WHERE competition_id = ? AND club_id = ?",
                status.name(), id, club);
    }

    public void withdraw(long id, long club) {
        jdbc.update("DELETE FROM group_competition_club WHERE competition_id = ? AND club_id = ?", id, club);
    }

    public List<Fixture> fixtures(long id) {
        return jdbc.query("SELECT * FROM group_competition_fixture WHERE competition_id = ? ORDER BY round_number, id",
                (row, index) -> new Fixture(row.getLong("id"), row.getLong("first_club_id"),
                        row.getLong("second_club_id"), row.getInt("round_number"),
                        row.getObject("first_score", Integer.class), row.getObject("second_score", Integer.class)), id);
    }

    public void addFixtures(long id, List<Fixture> fixtures) {
        jdbc.batchUpdate("INSERT INTO group_competition_fixture (competition_id, round_number, first_club_id, second_club_id) "
                + "VALUES (?, ?, ?, ?)", fixtures.stream().map(fixture -> new Object[]{
                    id, fixture.round, fixture.firstClubId, fixture.secondClubId
                }).collect(java.util.stream.Collectors.toList()));
    }

    public void score(long id, long fixtureId, int first, int second) {
        jdbc.update("UPDATE group_competition_fixture SET first_score = ?, second_score = ? WHERE competition_id = ? AND id = ?",
                first, second, id, fixtureId);
    }

    public void setState(long id, State state) {
        jdbc.update("UPDATE group_competition SET state = ? WHERE id = ?", state.name(), id);
    }
}
