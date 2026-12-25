package com.rally.group.dao;

import com.rally.group.dto.RecruitmentTalk.Message;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.Collections;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class RecruitmentTalkDao {
    private final JdbcTemplate jdbc;

    public RecruitmentTalkDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** The latest 50 messages before the given one, oldest first. */
    public List<Message> messages(long postId, String actor, Long before) {
        List<Message> page = jdbc.query("SELECT t.id, t.actor, t.body, t.created_at, " + MemberNames.name("m") + " AS member_name "
                        + "FROM group_recruitment_talk t" + MemberNames.join("m", "t.actor")
                        + "WHERE t.recruitment_id = ? AND (? IS NULL OR t.id < ?) ORDER BY t.id DESC LIMIT 50",
                (row, index) -> new Message(row.getLong("id"), row.getString("member_name"), row.getString("body"),
                        row.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                        actor.equals(row.getString("actor"))), postId, before, before);
        Collections.reverse(page);
        return page;
    }

    /** The author first, then everyone confirmed. */
    public List<String> participants(long postId) {
        return jdbc.query("SELECT " + MemberNames.name("m") + " AS member_name FROM ("
                        + "SELECT actor, 0 AS position FROM group_recruitment_owner WHERE recruitment_id = ? "
                        + "UNION ALL SELECT actor, id FROM group_application WHERE recruitment_id = ? AND status = 'APPROVED') p"
                        + MemberNames.join("m", "p.actor") + "ORDER BY p.position",
                (row, index) -> row.getString("member_name"), postId, postId);
    }

    public List<String> participantActors(long postId) {
        return jdbc.query("SELECT actor FROM group_recruitment_owner WHERE recruitment_id = ? "
                        + "UNION SELECT actor FROM group_application WHERE recruitment_id = ? AND status = 'APPROVED'",
                (row, index) -> row.getString(1), postId, postId);
    }

    public void add(long postId, String actor, String body) {
        jdbc.update("INSERT INTO group_recruitment_talk (recruitment_id, actor, body, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP(3))",
                postId, actor, body);
    }

    public boolean delete(long postId, long messageId, String actor) {
        return jdbc.update("DELETE FROM group_recruitment_talk WHERE recruitment_id = ? AND id = ? AND actor = ?",
                postId, messageId, actor) == 1;
    }
}
