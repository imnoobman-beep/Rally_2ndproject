package com.rally.group.dao;

import com.rally.group.dto.RecruitmentActivity.Applicant;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.security.GroupActor;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class RecruitmentApplicationDao {
    private final JdbcTemplate jdbc;

    public RecruitmentApplicationDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public void addOwner(long postId, String actor) {
        jdbc.update("INSERT INTO group_recruitment_owner (recruitment_id, actor) VALUES (?, ?)", postId, actor);
    }

    public Optional<String> owner(long postId) {
        return jdbc.query("SELECT actor FROM group_recruitment_owner WHERE recruitment_id = ?",
                (row, index) -> row.getString("actor"), postId).stream().findFirst();
    }

    public Optional<Status> status(long postId, String actor) {
        return jdbc.query("SELECT status FROM group_application WHERE recruitment_id = ? AND actor = ?",
                (row, index) -> Status.valueOf(row.getString("status")), postId, actor).stream().findFirst();
    }

    public int approvedCount(long postId) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM group_application WHERE recruitment_id = ? AND status = ?",
                Integer.class, postId, Status.APPROVED.name());
    }

    public List<Applicant> applicants(long postId) {
        return jdbc.query("SELECT id, actor, status FROM group_application WHERE recruitment_id = ? ORDER BY id",
                (row, index) -> new Applicant(row.getLong("id"), GroupActor.label(row.getString("actor")),
                        Status.valueOf(row.getString("status"))), postId);
    }

    public List<Long> activityIds(String actor) {
        return jdbc.query("SELECT recruitment_id FROM group_recruitment_owner WHERE actor = ? "
                        + "UNION SELECT recruitment_id FROM group_application WHERE actor = ? ORDER BY recruitment_id DESC",
                (row, index) -> row.getLong(1), actor, actor);
    }

    public void apply(long postId, String actor, Status previous) {
        if (previous == Status.CANCELLED) {
            changeOwn(postId, actor, Status.PENDING);
        } else {
            jdbc.update("INSERT INTO group_application (recruitment_id, actor, status) VALUES (?, ?, ?)",
                    postId, actor, Status.PENDING.name());
        }
    }

    public void changeOwn(long postId, String actor, Status status) {
        jdbc.update("UPDATE group_application SET status = ? WHERE recruitment_id = ? AND actor = ?",
                status.name(), postId, actor);
    }

    public boolean decide(long postId, long applicantId, Status decision) {
        return jdbc.update("UPDATE group_application SET status = ? WHERE recruitment_id = ? AND id = ? AND status = ?",
                decision.name(), postId, applicantId, Status.PENDING.name()) == 1;
    }
}
