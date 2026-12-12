package com.rally.group.command;

import com.rally.group.dao.RecruitmentApplicationDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.RecruitmentActivity;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.dto.RecruitmentDto;
import java.time.Instant;
import java.util.List;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class RecruitmentApplicationCommand {
    private final RecruitmentDao posts;
    private final RecruitmentApplicationDao applications;
    private final TransactionTemplate transactions;

    public RecruitmentApplicationCommand(RecruitmentDao posts, RecruitmentApplicationDao applications,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.posts = posts;
        this.applications = applications;
        this.transactions = transactions;
    }

    public RecruitmentActivity activity(long id, String actor) {
        return view(requirePost(id, false), actor, true);
    }

    public List<RecruitmentActivity> mine(String actor) {
        return applications.activityIds(actor).stream()
                .map(id -> view(requirePost(id, false), actor, false)).collect(Collectors.toList());
    }

    public RecruitmentActivity apply(long id, String actor) {
        return transactions.execute(transaction -> {
            RecruitmentDto post = requirePost(id, true);
            RecruitmentActivity state = view(post, actor, false);
            if (state.owner) throw new GroupActionException(HttpStatus.FORBIDDEN, "내 모집 글에는 신청할 수 없습니다.");
            if (!state.canApply) throw conflict("현재 신청할 수 없는 모집 글입니다.");
            applications.apply(id, actor, state.myStatus);
            return view(post, actor, false);
        });
    }

    public RecruitmentActivity cancel(long id, String actor) {
        return transactions.execute(transaction -> {
            RecruitmentDto post = requirePost(id, true);
            if (!view(post, actor, false).canCancel) throw conflict("취소할 수 있는 신청이 없습니다.");
            applications.changeOwn(id, actor, Status.CANCELLED);
            return view(post, actor, false);
        });
    }

    public RecruitmentActivity decide(long id, long applicantId, String actor, Status decision) {
        if (decision != Status.APPROVED && decision != Status.REJECTED) {
            throw new GroupActionException(HttpStatus.BAD_REQUEST, "승인 또는 거절을 선택해 주세요.");
        }
        return transactions.execute(transaction -> {
            RecruitmentDto post = requirePost(id, true);
            RecruitmentActivity state = view(post, actor, false);
            if (!state.owner) throw new GroupActionException(HttpStatus.FORBIDDEN, "작성자만 신청을 처리할 수 있습니다.");
            if (hasStarted(post) || (decision == Status.APPROVED && !state.open)) {
                throw conflict("모집이 마감되어 이 신청을 처리할 수 없습니다.");
            }
            if (!applications.decide(id, applicantId, decision)) throw conflict("처리할 수 있는 신청이 없습니다.");
            return view(post, actor, true);
        });
    }

    private RecruitmentActivity view(RecruitmentDto post, String actor, boolean includeApplicants) {
        String owner = applications.owner(post.id).orElse(null);
        boolean isOwner = actor != null && actor.equals(owner);
        Status status = actor == null ? null : applications.status(post.id, actor).orElse(null);
        int remaining = Math.max(0, post.capacity - applications.approvedCount(post.id));
        boolean started = hasStarted(post);
        boolean open = !started && remaining > 0 && owner != null;
        return new RecruitmentActivity(post, isOwner, open, remaining, status,
                actor != null && !isOwner && open && (status == null || status == Status.CANCELLED),
                !started && (status == Status.PENDING || status == Status.APPROVED),
                isOwner && includeApplicants ? applications.applicants(post.id) : List.of());
    }

    private RecruitmentDto requirePost(long id, boolean lock) {
        return (lock ? posts.lockById(id) : posts.findById(id))
                .orElseThrow(() -> new GroupActionException(HttpStatus.NOT_FOUND, "모집 글을 찾을 수 없습니다."));
    }

    private boolean hasStarted(RecruitmentDto post) {
        return !Instant.parse(post.startsAt).isAfter(Instant.now());
    }

    private GroupActionException conflict(String message) {
        return new GroupActionException(HttpStatus.CONFLICT, message);
    }
}
