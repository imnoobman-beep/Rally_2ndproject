package com.rally.group.dao;

import com.rally.group.dto.RecruitmentActivity.Applicant;
import com.rally.group.dto.RecruitmentActivity.Status;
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
        return jdbc.query("SELECT status FROM group_post_applicant WHERE recruitment_id = ? AND actor = ?",
                (row, index) -> Status.valueOf(row.getString("status")), postId, actor).stream().findFirst();
    }

    public boolean hasApplicants(long postId) {
        return jdbc.queryForObject("SELECT EXISTS (SELECT 1 FROM group_post_applicant WHERE recruitment_id = ?)",
                Boolean.class, postId);
    }

    public List<String> unresolvedActors(long postId, boolean includeApproved) {
        return jdbc.query("SELECT actor FROM group_post_applicant WHERE recruitment_id = ? "
                        + "AND (status = 'PENDING' OR (? AND status = 'APPROVED'))",
                (row, index) -> row.getString(1), postId, includeApproved);
    }

    public Optional<String> pendingActor(long postId, long applicantId) {
        return jdbc.query("SELECT actor FROM group_post_applicant WHERE recruitment_id = ? AND id = ? AND status = 'PENDING'",
                (row, index) -> row.getString(1), postId, applicantId).stream().findFirst();
    }

    public List<Applicant> applicants(long postId) {
        return jdbc.query("SELECT a.id, a.status, COALESCE(p.message, cm.message) AS message, " + MemberNames.levelColumns("m") + ", " + MemberNames.name("m") + " AS member_name FROM group_post_applicant a "
                        + "LEFT JOIN group_application p ON p.id = a.id AND p.recruitment_id = a.recruitment_id AND p.actor = a.actor "
                        // A join message belongs to the member's current application only, not to earlier ones.
                        + "LEFT JOIN group_membership_source s ON s.member_id = a.id AND s.recruitment_id = a.recruitment_id "
                        + "LEFT JOIN group_club_member cm ON cm.id = s.member_id AND cm.actor = a.actor"
                        + MemberNames.join("m", "a.actor") + "WHERE a.recruitment_id = ? ORDER BY a.id",
                (row, index) -> {
                    Applicant applicant = new Applicant(row.getLong("id"), row.getString("member_name"),
                            Status.valueOf(row.getString("status")), row.getString("message"));
                    applicant.level = MemberNames.level(row);
                    return applicant;
                }, postId);
    }

    public List<Long> activityIds(String actor) {
        return jdbc.query("SELECT o.recruitment_id FROM group_recruitment_owner o "
                        + "LEFT JOIN group_recruitment_rules r ON r.recruitment_id = o.recruitment_id "
                        + "WHERE o.actor = ? AND COALESCE(r.lifecycle, 'ACTIVE') <> 'DELETED' "
                        + "UNION SELECT recruitment_id FROM group_post_applicant WHERE actor = ? ORDER BY recruitment_id DESC",
                (row, index) -> row.getLong(1), actor, actor);
    }

    public void apply(long postId, String actor, String message) {
        jdbc.update("INSERT INTO group_application (recruitment_id, actor, status, message) VALUES (?, ?, 'PENDING', ?) AS fresh "
                + "ON DUPLICATE KEY UPDATE status = 'PENDING', message = fresh.message", postId, actor, message);
    }

    public void changeOwn(long postId, String actor, Status status) {
        jdbc.update("UPDATE group_application SET status = ? WHERE recruitment_id = ? AND actor = ?",
                status.name(), postId, actor);
    }

    public void cancelApplications(long postId, boolean includeApproved) {
        jdbc.update("UPDATE group_application SET status = 'CANCELLED' WHERE recruitment_id = ? "
                        + "AND (status = 'PENDING' OR (? AND status = 'APPROVED'))",
                postId, includeApproved);
    }

    public boolean decide(long postId, long applicantId, Status decision) {
        return jdbc.update("UPDATE group_application SET status = ? WHERE recruitment_id = ? AND id = ? AND status = 'PENDING'",
                decision.name(), postId, applicantId) == 1;
    }
}
