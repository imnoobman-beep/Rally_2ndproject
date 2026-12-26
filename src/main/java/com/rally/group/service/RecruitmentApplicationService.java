package com.rally.group.service;

import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.RecruitmentApplicationDao;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.RecruitmentActivity;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.Lifecycle;
import com.rally.group.dto.RecruitmentDto.State;
import com.rally.group.dto.RecruitmentDto.Type;
import java.time.Instant;
import java.util.List;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

@Service
public class RecruitmentApplicationService {
    private final RecruitmentService posts;
    private final RecruitmentApplicationDao applications;
    private final ClubCommunityService clubs;
    private final ClubCommunityDao community;
    private final GroupAlertDao alerts;
    private final MatchLinkService matches;

    public RecruitmentApplicationService(RecruitmentService posts, RecruitmentApplicationDao applications,
            ClubCommunityService clubs, ClubCommunityDao community, GroupAlertDao alerts,
            MatchLinkService matches) {
        this.posts = posts;
        this.applications = applications;
        this.clubs = clubs;
        this.community = community;
        this.alerts = alerts;
        this.matches = matches;
    }

    public RecruitmentActivity activity(long id, String actor) {
        RecruitmentActivity state = view(posts.requirePost(id), actor, true);
        if (state.post.lifecycle == Lifecycle.DELETED && !state.owner && state.myStatus == null) {
            throw missing("모집 글을 찾을 수 없습니다.");
        }
        return state;
    }

    public List<RecruitmentActivity> mine(String actor) {
        return applications.activityIds(actor).stream()
                .map(id -> view(posts.requirePost(id), actor, false)).collect(Collectors.toList());
    }

    public RecruitmentActivity apply(long id, String actor, String message) {
        return posts.change(id, post -> {
            RecruitmentActivity state = view(post, actor, false);
            if (state.owner) throw forbidden("내 모집 글에는 신청할 수 없습니다.");
            if (!state.canApply) throw conflict("현재 신청할 수 없는 모집 글입니다.");
            if (post.type == Type.MEMBER) {
                clubs.requestJoin(post.clubId, actor, post.id, message);
            } else {
                applications.apply(id, actor, applicationMessage(message));
                applications.owner(id).ifPresent(owner -> alerts.send(owner, "RECRUITMENT",
                        (post.state == State.FULL ? "새 대기 신청 · " : "새 참가 신청 · ") + post.title, post.clubId, id));
            }
            return view(posts.requirePost(id), actor, false);
        });
    }

    public RecruitmentActivity cancel(long id, String actor) {
        return posts.change(id, post -> {
            if (!view(post, actor, false).canCancel) throw conflict("취소할 수 있는 신청이 없습니다.");
            if (post.type == Type.MEMBER) community.leave(post.clubId, actor);
            else applications.changeOwn(id, actor, Status.CANCELLED);
            matches.syncRecruitment(id, post.clubId);
            // Club members waiting for the linked event come first; the author then picks from the waiting applicants.
            if (post.eventId != null) clubs.fillFromWaitlist(post.clubId, post.eventId);
            if (post.remaining == 0 && posts.requirePost(id).canApprove()) {
                int waiting = applications.unresolvedActors(id, false).size();
                if (waiting > 0) applications.owner(id).ifPresent(owner -> alerts.send(owner, "RECRUITMENT",
                        "빈자리 발생 · 대기 " + waiting + "명 · " + post.title, post.clubId, id));
            }
            return view(posts.requirePost(id), actor, false);
        });
    }

    public RecruitmentActivity decide(long id, long applicantId, String actor, Status decision) {
        if (decision != Status.APPROVED && decision != Status.REJECTED) throw invalid("승인 또는 거절을 선택해 주세요.");
        return posts.change(id, post -> {
            posts.requireOwner(post, actor);
            if (post.isCancelled() || (decision == Status.APPROVED && !post.canApprove())) {
                throw conflict("현재 모집 상태에서는 이 신청을 처리할 수 없습니다.");
            }
            String applicant = applications.pendingActor(id, applicantId)
                    .orElseThrow(() -> conflict("처리할 수 있는 신청이 없습니다."));
            if (post.type == Type.MEMBER) {
                clubs.decideMembership(post.clubId, applicantId, decision == Status.APPROVED);
            } else {
                if (decision == Status.APPROVED && post.type == Type.GUEST && !eligibleForGuest(post, applicant)) {
                    throw conflict("이미 동호회 회원이거나 이 일정에 참가한 사용자입니다.");
                }
                if (!applications.decide(id, applicantId, decision)) throw conflict("처리할 수 있는 신청이 없습니다.");
                alerts.send(applicant, "RECRUITMENT", (decision == Status.APPROVED ? "참가 확정 · " : "참가 거절 · ")
                        + post.title, post.clubId, id);
            }
            return view(posts.requirePost(id), actor, true);
        });
    }

    private boolean eligibleForGuest(RecruitmentDto post, String actor) {
        return post.eventId != null && !ClubCommunityService.isMember(clubs.status(post.clubId, actor))
                && !clubs.event(post.clubId, post.eventId, actor).attending;
    }

    private boolean eligible(RecruitmentDto post, String actor) {
        if (post.type == Type.GUEST) return eligibleForGuest(post, actor);
        if (post.type == Type.MEMBER) {
            Membership current = clubs.status(post.clubId, actor);
            return !ClubCommunityService.isMember(current) && current != Membership.PENDING;
        }
        return true;
    }

    private RecruitmentActivity view(RecruitmentDto post, String actor, boolean includeApplicants) {
        boolean owner = posts.owns(post, actor);
        Status status = actor == null ? null : applications.status(post.id, actor).orElse(null);
        boolean open = post.state == State.OPEN;
        // A full post still takes applications, which wait until the author can approve them.
        boolean waitable = post.state == State.FULL && post.lifecycle == Lifecycle.ACTIVE && post.type != Type.MEMBER;
        boolean canApply = actor != null && !owner && (open || waitable)
                && (status == null || status == Status.CANCELLED || status == Status.REJECTED) && eligible(post, actor);
        boolean canCancel = !post.isCancelled() && (status == Status.PENDING || (status == Status.APPROVED
                && post.type != Type.MEMBER && Instant.parse(post.startsAt).isAfter(Instant.now())));
        RecruitmentActivity result = new RecruitmentActivity(post, owner, open, post.remaining, status,
                canApply, canCancel, owner && includeApplicants ? applications.applicants(post.id) : List.of());
        result.canTalk = RecruitmentTalkService.canTalk(post, owner, status);
        return result;
    }
}
