package com.rally.group.dao;

import com.rally.group.dto.ClubFinance.*;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class ClubFinanceDao {
    private static final String CASH = "SELECT direction, amount, booked_on FROM group_club_ledger WHERE club_id = ? "
            + "UNION ALL SELECT 'INCOME', l.amount, DATE(l.paid_at + INTERVAL 9 HOUR) "
            + "FROM group_fee_line l JOIN group_fee_batch b ON b.id = l.batch_id WHERE b.club_id = ? AND l.paid_at IS NOT NULL";
    private final JdbcTemplate jdbc;

    public ClubFinanceDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<Charge> charges(long clubId, String actor, boolean manager) {
        return jdbc.query("SELECT l.id, l.actor, l.amount, l.paid_at, b.id AS batch_id, b.title, b.due_on, b.event_id, b.batch_key, "
                + MemberNames.name("m") + " AS member_name "
                + "FROM group_fee_line l JOIN group_fee_batch b ON b.id = l.batch_id" + MemberNames.join("m", "l.actor")
                + "WHERE b.club_id = ? AND (? OR l.actor = ?) ORDER BY b.due_on DESC, b.id DESC, l.id",
                (row, index) -> {
                    LocalDateTime paidAt = row.getObject("paid_at", LocalDateTime.class);
                    Charge charge = new Charge(row.getLong("id"), row.getLong("batch_id"), row.getString("title"),
                            row.getString("member_name"), row.getObject("due_on", LocalDate.class).toString(),
                            paidAt == null ? null : paidAt.toInstant(ZoneOffset.UTC).toString(),
                              row.getObject("event_id", Long.class), row.getInt("amount"), row.getString("actor").equals(actor));
                    String key = row.getString("batch_key");
                    charge.period = key.startsWith("MONTH:") ? key.substring(6) : null;
                    return charge;
                }, clubId, manager, actor);
    }

    public List<Entry> entries(long clubId, LocalDate from, LocalDate until) {
        return jdbc.query("SELECT id, direction, title, booked_on, amount FROM group_club_ledger "
                + "WHERE club_id = ? AND booked_on >= ? AND booked_on < ? ORDER BY booked_on DESC, id DESC",
                (row, index) -> new Entry(row.getLong("id"), Direction.valueOf(row.getString("direction")),
                        row.getString("title"), row.getObject("booked_on", LocalDate.class).toString(), row.getInt("amount")),
                clubId, from, until);
    }

    public long[] totals(long clubId, LocalDate from, LocalDate until) {
        return jdbc.queryForObject("SELECT COALESCE(SUM(IF(direction = 'INCOME', amount, -amount)), 0) AS balance, "
                + "COALESCE(SUM(IF(direction = 'INCOME' AND booked_on >= ? AND booked_on < ?, amount, 0)), 0) AS income, "
                + "COALESCE(SUM(IF(direction = 'EXPENSE' AND booked_on >= ? AND booked_on < ?, amount, 0)), 0) AS expense "
                + "FROM (" + CASH + ") movements",
                (row, index) -> new long[]{row.getLong("balance"), row.getLong("income"), row.getLong("expense")},
                from, until, from, until, clubId, clubId);
    }

    public boolean batchExists(long clubId, String key) {
        return jdbc.queryForObject("SELECT EXISTS (SELECT 1 FROM group_fee_batch WHERE club_id = ? AND batch_key = ?)",
                Boolean.class, clubId, key);
    }

    public boolean batchMatches(long clubId, String key, LocalDate dueOn, int amount, boolean event) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT b.id FROM group_fee_batch b JOIN group_fee_line l ON l.batch_id = b.id "
                + "WHERE b.club_id = ? AND b.batch_key = ? AND b.due_on = ? GROUP BY b.id HAVING "
                + (event ? "SUM(l.amount) = ?" : "MIN(l.amount) = ? AND MAX(l.amount) = ?") + ")",
                Boolean.class, event ? new Object[]{clubId, key, dueOn, amount}
                        : new Object[]{clubId, key, dueOn, amount, amount}));
    }

    public void addCharges(long clubId, String key, Long eventId, String title, LocalDate dueOn, Map<String, Integer> amounts) {
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO group_fee_batch (club_id, batch_key, event_id, title, due_on) VALUES (?, ?, ?, ?, ?)",
                    Statement.RETURN_GENERATED_KEYS);
            statement.setLong(1, clubId);
            statement.setString(2, key);
            statement.setObject(3, eventId);
            statement.setString(4, title);
            statement.setObject(5, dueOn);
            return statement;
        }, keys);
        long batchId = keys.getKey().longValue();
        jdbc.batchUpdate("INSERT INTO group_fee_line (batch_id, actor, amount) VALUES (?, ?, ?)",
                amounts.entrySet().stream().map(entry -> new Object[]{batchId, entry.getKey(), entry.getValue()})
                        .collect(java.util.stream.Collectors.toList()));
    }

    public boolean markPaid(long clubId, long lineId, boolean paid) {
        int updated = jdbc.update("UPDATE group_fee_line l JOIN group_fee_batch b ON b.id = l.batch_id "
                + "SET l.paid_at = IF(?, COALESCE(l.paid_at, UTC_TIMESTAMP(3)), NULL) WHERE b.club_id = ? AND l.id = ?",
                paid, clubId, lineId);
        return updated == 1 || Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM group_fee_line l JOIN group_fee_batch b ON b.id = l.batch_id WHERE b.club_id = ? AND l.id = ?)",
                Boolean.class, clubId, lineId));
    }

    public boolean addEntry(long clubId, EntryInput input, LocalDate bookedOn) {
        jdbc.update("INSERT INTO group_club_ledger (club_id, direction, title, amount, booked_on, request_key) "
                + "VALUES (?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE id = group_club_ledger.id",
                clubId, input.direction.name(), input.title, input.amount, bookedOn, input.requestKey);
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM group_club_ledger WHERE club_id = ? AND request_key = ? "
                + "AND direction = ? AND BINARY title = BINARY ? AND amount = ? AND booked_on = ?)",
                Boolean.class, clubId, input.requestKey, input.direction.name(), input.title, input.amount, bookedOn));
    }
}
