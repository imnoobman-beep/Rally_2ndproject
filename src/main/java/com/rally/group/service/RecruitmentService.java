package com.rally.group.service;

import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.RecruitmentApplicationDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.ClubCommunity.Event;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.CreateRequest;
import com.rally.group.dto.RecruitmentDto.Lifecycle;
import com.rally.group.dto.RecruitmentDto.State;
import com.rally.group.dto.RecruitmentDto.Type;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.function.Function;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import static com.rally.group.service.GroupInput.*;

@Service
public class RecruitmentService {
    private final RecruitmentDao posts;
    private final RecruitmentApplicationDao applications;
    private final ClubCommunityDao community;
    private final ClubCommunityService clubs;
    private final TransactionTemplate transactions;
    private final GroupAlertDao alerts;
    private final MatchLinkService matches;

    public RecruitmentService(RecruitmentDao posts, RecruitmentApplicationDao applications, ClubCommunityDao community,
            ClubCommunityService clubs, GroupAlertDao alerts, MatchLinkService matches,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.posts = posts;
        this.applications = applications;
        this.community = community;
        this.clubs = clubs;
        this.transactions = transactions;
        this.alerts = alerts;
        this.matches = matches;
    }

    public List<RecruitmentDto> list() {
        return posts.upcoming();
    }

    public Optional<RecruitmentDto> find(long id) {
        return posts.findById(id).filter(post -> post.lifecycle != Lifecycle.DELETED);
    }

    public RecruitmentDto create(CreateRequest input, String actor) {
        validateText(input);
        if (input.type == null) throw invalid("모집 유형을 선택해 주세요.");
        if ((input.type == Type.MEMBER || input.type == Type.GUEST) && input.clubId == null) {
            throw invalid("운영 중인 동호회에서 이 모집을 등록해 주세요.");
        }
        if ((input.type == Type.GUEST) != (input.eventId != null)) throw invalid("게스트 모집에 동호회 일정을 연결해 주세요.");

        return transactions.execute(transaction -> {
            if (input.clubId != null) {
                clubs.lockClub(input.clubId);
                clubs.requireOwner(input.clubId, actor);
                clubs.requireOpen(input.clubId);
            }
            Instant startsAt = validateDetails(input, actor, null);
            Instant deadline = deadline(input, startsAt);
            long id = posts.insert(input, utc(startsAt), utc(deadline));
            applications.addOwner(id, actor);
            return requirePost(id);
        });
    }

    public RecruitmentDto edit(long id, CreateRequest input, String actor) {
        return change(id, post -> {
            requireOwner(post, actor);
            if (post.lifecycle != Lifecycle.ACTIVE || post.isCancelled()
                    || !Instant.parse(post.deadline).isAfter(Instant.now())) {
                throw conflict("모집 중인 글만 수정할 수 있습니다.");
            }
            validateText(input);
            if (applications.hasApplicants(id)) {
                posts.editText(id, input.title, input.description);
            } else {
                input.clubId = post.clubId;
                input.eventId = post.eventId;
                input.type = post.type;
                if (!input.venueInfoProvided && input.venueInfo == null && post.location.equals(input.location)) {
                    input.venueInfo = post.venueInfo;
                }
                Instant startsAt = validateDetails(input, actor, id);
                posts.editDetails(id, input, utc(startsAt), utc(deadline(input, startsAt)));
            }
            return requirePost(id);
        });
    }

    public RecruitmentDto changeState(long id, Lifecycle target, String actor) {
        if (target != Lifecycle.CLOSED && target != Lifecycle.CANCELLED && target != Lifecycle.DELETED) {
            throw invalid("마감, 취소 또는 삭제를 선택해 주세요.");
        }
        return change(id, post -> {
            requireOwner(post, actor);
            if (post.lifecycle == target) return post;
            if (post.lifecycle == Lifecycle.DELETED || (target != Lifecycle.DELETED && post.isCancelled())) {
                throw conflict("이미 종료된 모집입니다.");
            }
            if (target != Lifecycle.DELETED && !Instant.parse(post.startsAt).isAfter(Instant.now())) {
                throw conflict("이미 시작한 모집입니다.");
            }
            if (target == Lifecycle.CLOSED && post.state != State.OPEN && post.state != State.FULL) {
                throw conflict("현재 모집을 마감할 수 없습니다.");
            }
            if (target == Lifecycle.DELETED && post.eventId != null && !post.isCancelled()
                    && Instant.parse(post.startsAt).isAfter(Instant.now())) {
                throw conflict("연결된 게스트 모집은 먼저 취소해 주세요.");
            }
            posts.changeLifecycle(post, target);
            if (target != Lifecycle.CLOSED) {
                boolean cancelApproved = post.type != Type.MEMBER && Instant.parse(post.startsAt).isAfter(Instant.now());
                alerts.notifyOthers(applications.unresolvedActors(id, cancelApproved), actor, "RECRUITMENT",
                        "모집 신청 취소 · " + post.title, post.clubId, id);
                if (post.type == Type.MEMBER) {
                    community.cancelLinkedRequests(id);
                } else {
                    applications.cancelApplications(id, cancelApproved);
                    matches.syncRecruitment(id, post.clubId);
                    if (cancelApproved && post.eventId != null) clubs.fillFromWaitlist(post.clubId, post.eventId);
                }
            }
            return requirePost(id);
        });
    }

    <T> T change(long id, Function<RecruitmentDto, T> action) {
        Long clubId = posts.clubId(id).orElse(null);
        return transactions.execute(transaction -> {
            if (clubId != null) clubs.lockClub(clubId);
            if (!posts.lock(id)) throw missing("모집 글을 찾을 수 없습니다.");
            return action.apply(requirePost(id));
        });
    }

    RecruitmentDto requirePost(long id) {
        return posts.findById(id).orElseThrow(() -> missing("모집 글을 찾을 수 없습니다."));
    }

    boolean owns(RecruitmentDto post, String actor) {
        return actor != null && applications.owner(post.id).map(actor::equals).orElse(false)
                && (post.clubId == null || clubs.status(post.clubId, actor) == Membership.OWNER);
    }

    void requireOwner(RecruitmentDto post, String actor) {
        if (!owns(post, actor)) throw forbidden("모집 작성자만 처리할 수 있습니다.");
    }

    private void validateText(CreateRequest input) {
        input.title = text(input.title, "제목", 120, true);
        input.description = text(input.description, "설명", 1000, false);
    }

    private Instant validateDetails(CreateRequest input, String actor, Long editingId) {
        input.capacity = number(input.capacity, 1, 999, "모집 인원");
        input.fee = number(input.fee == null ? 0 : input.fee, 0, 10_000_000, "참가비");
        input.format = text(input.format, "경기 방식", 24, false);
        if (!Set.of("", "SINGLES", "DOUBLES", "MIXED_DOUBLES").contains(input.format)) throw invalid("경기 방식을 선택해 주세요.");
        input.courtStatus = text(input.courtStatus, "코트 상태", 16, false);
        if (!Set.of("", "BOOKED", "UNCONFIRMED").contains(input.courtStatus)) throw invalid("코트 확보 상태를 선택해 주세요.");
        if (input.type != Type.PARTNER) input.format = "";
        if (input.type != Type.PICKUP) input.courtStatus = "";
        if (input.type != Type.PICKUP) input.minimum = null;
        if (input.minimum != null) number(input.minimum, 1, input.capacity, "최소 참가 인원");
        if (input.eventId == null) {
            input.location = text(input.location, "장소", 120, true);
            input.venueInfo = venue(input.venueInfo, input.location);
            return future(input.startsAt, input.type == Type.MEMBER ? "가입 활동 기준일" : "활동 일시");
        }
        Event event = clubs.event(input.clubId, input.eventId, actor);
        if (event.cancelled || !Instant.parse(event.deadline).isAfter(Instant.now())) throw conflict("참가 신청이 닫힌 일정입니다.");
        if (event.guestRecruitmentId != null && !Objects.equals(event.guestRecruitmentId, editingId)) {
            throw conflict("이 일정에 이미 게스트 모집이 연결되어 있습니다.");
        }
        if (event.capacity != null && input.capacity > event.capacity - event.attendees) {
            throw invalid("게스트 모집 인원이 일정의 남은 정원을 넘습니다.");
        }
        input.location = event.venue;
        input.venueInfo = event.venueInfo;
        input.fee = event.fee;
        if (input.deadline == null) input.deadline = event.deadline;
        if (future(input.deadline, "신청 마감").isAfter(Instant.parse(event.deadline))) {
            throw invalid("게스트 모집은 일정 신청 마감 이전에 종료되어야 합니다.");
        }
        return Instant.parse(event.startsAt);
    }

    private Instant deadline(CreateRequest input, Instant startsAt) {
        Instant deadline = input.deadline == null ? startsAt : future(input.deadline, "신청 마감");
        if (deadline.isAfter(startsAt)) throw invalid("신청 마감은 활동 일시 이전이어야 합니다.");
        return deadline;
    }

    private static LocalDateTime utc(Instant time) {
        return LocalDateTime.ofInstant(time, ZoneOffset.UTC);
    }
}
