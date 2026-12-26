package com.rally.group.service;

import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dao.ClubDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.RecruitmentApplicationDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.ClubCommunity;
import com.rally.group.dto.ClubCommunity.*;
import com.rally.group.dto.ClubDto;
import com.rally.group.dto.RecruitmentDto;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Objects;
import com.rally.group.dto.VenueInfo;
import java.util.Set;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import static com.rally.group.service.GroupInput.*;

@Service
public class ClubCommunityService {
    private final ClubDao clubs;
    private final ClubCommunityDao community;
    private final RecruitmentDao posts;
    private final RecruitmentApplicationDao applications;
    private final GroupAlertDao alerts;
    private final MatchLinkService matches;
    private final TransactionTemplate transactions;

    public ClubCommunityService(ClubDao clubs, ClubCommunityDao community, RecruitmentDao posts,
            RecruitmentApplicationDao applications, GroupAlertDao alerts, MatchLinkService matches,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.clubs = clubs;
        this.community = community;
        this.posts = posts;
        this.applications = applications;
        this.alerts = alerts;
        this.matches = matches;
        this.transactions = transactions;
    }

    public List<ClubDto> mine(String actor, boolean applicationsOnly) {
        return clubs.mine(actor, applicationsOnly);
    }

    public List<MyEvent> myEvents(String actor) {
        return community.myEvents(actor);
    }

    public ClubDto save(Long id, String actor, ClubDto.Input input) {
        input.name = text(input.name, "동호회 이름", 120, true);
        input.region = text(input.region, "활동 지역", 120, true);
        input.venue = text(input.venue, "주 이용 구장", 120, true);
        input.venueInfo = venue(input.venueInfo, input.venue);
        input.schedule = text(input.schedule, "정기 모임 안내", 120, true);
        input.description = text(input.description, "소개", 1000, false);
        input.joinTerms = text(input.joinTerms, "가입 조건", 500, false);
        input.weekdayMask = input.weekdayMask == null ? 0 : number(input.weekdayMask, 0, 127, "활동 요일");
        input.activityPeriod = input.activityPeriod == null ? "" : input.activityPeriod;
        if (!Set.of("", "MORNING", "AFTERNOON", "EVENING").contains(input.activityPeriod)) {
            throw invalid("활동 시간대를 선택해 주세요.");
        }
        if (input.monthlyFee != null) number(input.monthlyFee, 0, 10_000_000, "월 회비");
        return transactions.execute(transaction -> {
            long clubId;
            if (id == null) {
                clubId = clubs.create(actor, input);
            } else {
                lockClub(id);
                requireOwner(id, actor);
                requireOpen(id);
                if (!input.venueInfoProvided && input.venueInfo == null) {
                    ClubDto old = clubs.find(id, actor).orElseThrow();
                    if (old.venue.equals(input.venue)) input.venueInfo = old.venueInfo;
                }
                clubs.update(id, input);
                clubId = id;
            }
            clubs.saveProfile(clubId, input);
            return clubs.find(clubId, actor).orElseThrow();
        });
    }

    public ClubCommunity view(long id, String actor) {
        return transactions.execute(transaction -> {
            lockClub(id);
            ClubDto club = clubs.find(id, actor).orElseThrow(() -> missing("동호회를 찾을 수 없습니다."));
            Membership membership = actor == null ? Membership.NONE : club.membership;
            boolean member = isMember(membership);
            boolean manager = member && manages(id, actor);
            ClubCommunity result = new ClubCommunity(actor != null, membership,
                    manager ? community.pending(id) : List.of(),
                    member ? community.members(id) : List.of(),
                    member ? community.notices(id) : List.of(),
                    member ? community.events(id, actor) : List.of());
            result.closed = club.closed;
            result.staff = manager && membership != Membership.OWNER;
            if (member) result.memberProfiles = community.memberProfiles(id, membership == Membership.OWNER);
            return result;
        });
    }

    public ClubCommunity join(long id, String actor, String message) {
        return change(id, actor, () -> {
            if (status(id, actor) != Membership.PENDING) requestJoin(id, actor, null, message);
        });
    }

    void requestJoin(long id, String actor, Long postId, String message) {
        Membership status = status(id, actor);
        if (isMember(status) || status == Membership.PENDING) throw conflict("이미 가입했거나 처리 중인 가입 신청이 있습니다.");
        community.join(id, actor, postId, applicationMessage(message));
        clubs.owner(id).ifPresent(owner -> alerts.send(owner, "CLUB", "새 동호회 가입 신청", id, postId));
        alerts.notifyOthers(community.staffActors(id), actor, "CLUB", "새 동호회 가입 신청", id, postId);
    }

    // Members may still leave after the club has closed.
    public ClubCommunity leave(long id, String actor) {
        return changeAny(id, actor, () -> {
            Membership status = status(id, actor);
            if (status != Membership.PENDING && status != Membership.MEMBER) {
                throw conflict("취소할 가입 신청이나 멤버십이 없습니다.");
            }
            community.leave(id, actor);
            matches.syncClub(id);
            fillFromWaitlists(id);
        });
    }

    public ClubCommunity removeMember(long id, long memberId, String actor) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            String member = community.activeMemberActor(id, memberId)
                    .orElseThrow(() -> conflict("현재 동호회 회원을 찾을 수 없습니다."));
            if (member.equals(actor)) throw forbidden("운영자 자신의 회원 자격은 종료할 수 없습니다.");
            community.leave(id, member);
            matches.syncClub(id);
            fillFromWaitlists(id);
            alerts.send(member, "CLUB", "동호회 회원 자격 종료", id, null);
        });
    }

    /** Staff share the daily work: notices, schedule, check-ins, join requests and board clean-up. */
    public ClubCommunity appoint(long id, long memberId, String actor, boolean staff) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            String member = community.activeMemberActor(id, memberId)
                    .orElseThrow(() -> conflict("현재 동호회 회원을 찾을 수 없습니다."));
            if (member.equals(actor)) throw conflict("동호회 운영자는 운영진으로 지정할 수 없습니다.");
            if (community.isStaff(id, member) == staff) return;
            community.setStaff(id, memberId, staff);
            alerts.send(member, "CLUB", staff ? "동호회 운영진으로 지정되었습니다" : "동호회 운영진에서 해제되었습니다", id, null);
        });
    }

    public ClubCommunity decide(long id, long memberId, String actor, boolean approve) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            decideMembership(id, memberId, approve);
        });
    }

    void decideMembership(long id, long memberId, boolean approve) {
        String actor = community.pendingActor(id, memberId).orElseThrow(() -> conflict("처리할 수 있는 가입 신청이 없습니다."));
        Long postId = community.source(memberId).orElse(null);
        if (approve) {
            community.source(memberId).flatMap(posts::findById).ifPresent(post -> {
                if (!post.canApprove()) throw conflict("모집 기한이 지났거나 모집 인원이 찼습니다.");
            });
        }
        if (!community.decide(id, memberId, approve ? Membership.MEMBER : Membership.REJECTED)) {
            throw conflict("처리할 수 있는 가입 신청이 없습니다.");
        }
        alerts.send(actor, "CLUB", approve ? "동호회 가입 승인" : "동호회 가입 거절", id, postId);
    }

    public ClubCommunity addNotice(long id, String actor, String title, String body) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            String topic = text(title, "제목", 120, true);
            community.addNotice(id, topic, text(body, "내용", 1000, true));
            alerts.notifyOthers(community.memberActors(id), actor, "CLUB", "새 공지 · " + topic, id, null);
        });
    }

    public ClubCommunity editNotice(long id, long noticeId, String actor, String title, String body) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            if (!community.editNotice(id, noticeId, text(title, "제목", 120, true), text(body, "내용", 1000, true))) {
                throw missing("공지를 찾을 수 없습니다.");
            }
        });
    }

    public ClubCommunity deleteNotice(long id, long noticeId, String actor) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            if (!community.deleteNotice(id, noticeId)) throw missing("공지를 찾을 수 없습니다.");
        });
    }

    public ClubCommunity handOver(long id, long memberId, String actor) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            String next = community.activeMemberActor(id, memberId)
                    .orElseThrow(() -> conflict("현재 동호회 회원을 찾을 수 없습니다."));
            if (next.equals(actor)) throw conflict("이미 동호회 운영자입니다.");
            clubs.changeOwner(id, next);
            community.handOver(id, actor, next);
            alerts.send(next, "CLUB", "동호회 운영자로 지정되었습니다", id, null);
            List<String> others = community.memberActors(id);
            others.remove(next);
            alerts.notifyOthers(others, actor, "CLUB", "동호회 운영자가 변경되었습니다", id, null);
        });
    }

    /** Ends the club: everything still ahead is cancelled, while past activity, posts and finances stay readable. */
    public ClubCommunity close(long id, String actor) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            String name = clubs.find(id, actor).orElseThrow().name;
            Instant now = Instant.now();
            for (Event event : community.events(id, actor)) {
                if (!event.cancelled && Instant.parse(event.startsAt).isAfter(now)) cancel(id, event, actor, community.memberActors(id));
            }
            for (RecruitmentDto post : posts.findForClub(id)) {
                if (post.isCancelled() || !Instant.parse(post.startsAt).isAfter(now)) continue;
                posts.changeLifecycle(post, RecruitmentDto.Lifecycle.CANCELLED);
                if (post.type == RecruitmentDto.Type.MEMBER) continue;
                alerts.notifyOthers(applications.unresolvedActors(post.id, true), actor, "RECRUITMENT",
                        "모집 신청 취소 · " + post.title, id, post.id);
                applications.cancelApplications(post.id, true);
            }
            alerts.notifyOthers(community.pendingActors(id), actor, "CLUB", "동호회 운영 종료로 가입 신청 취소 · " + name, id, null);
            matches.syncClub(id);
            community.cancelPending(id);
            alerts.notifyOthers(community.memberActors(id), actor, "CLUB", "동호회 운영 종료 · " + name, id, null);
            clubs.close(id);
        });
    }

    public ClubCommunity addEvent(long id, String actor, EventInput input) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            Instant startsAt = future(input.startsAt, "모임 일시");
            Instant endsAt = eventEnd(input.endsAt, startsAt);
            Instant deadline = input.deadline == null ? startsAt : future(input.deadline, "신청 마감");
            if (deadline.isAfter(startsAt)) throw invalid("신청 마감은 모임 시작 이전이어야 합니다.");
            String title = text(input.title, "일정 제목", 120, true);
            String venue = text(input.venue, "장소", 120, true);
            VenueInfo venueInfo = venue(input.venueInfo, venue);
            EventType type = input.type == null ? EventType.REGULAR : input.type;
            if (type == EventType.EXCHANGE) throw invalid("교류전 일정 유형은 더 이상 등록할 수 없습니다.");
            int capacity = number(input.capacity == null ? 999 : input.capacity, 1, 999, "참가 정원");
            int fee = number(input.fee == null ? 0 : input.fee, 0, 10_000_000, "참가비");
            int count = number(input.repeatCount == null ? 1 : input.repeatCount, 1, 12, "등록 회차");
            int weeks = number(input.repeatEveryWeeks == null ? 1 : input.repeatEveryWeeks, 1, 4, "반복 간격");
            int created = 0;
            for (int index = 0; index < count; index++) {
                long days = 7L * index * weeks;
                Instant occurrence = startsAt.plus(days, ChronoUnit.DAYS);
                Instant cutoff = deadline.plus(days, ChronoUnit.DAYS);
                Instant end = endsAt == null ? null : endsAt.plus(days, ChronoUnit.DAYS);
                if (utc(occurrence).getYear() > 9999 || (end != null && utc(end).getYear() > 9999)) throw invalid("반복 일정의 마지막 일시 범위를 확인해 주세요.");
                var existing = community.scheduledOccurrence(id, title, venue, utc(occurrence));
                if (existing.isPresent()) {
                    Event event = existing.get();
                    if (event.type != type || !cutoff.equals(Instant.parse(event.deadline))
                            || !Integer.valueOf(capacity).equals(event.capacity) || event.fee != fee
                            || !Objects.equals(venueInfo, event.venueInfo)
                            || !Objects.equals(end, event.endsAt == null ? null : Instant.parse(event.endsAt))) {
                        throw conflict("같은 제목과 장소로 시작 시간이 겹치는 일정이 있습니다.");
                    }
                    continue;
                }
                community.addEvent(id, title, utc(occurrence), end == null ? null : utc(end), venue, type, utc(cutoff), capacity, fee, venueInfo);
                created++;
            }
            if (created > 0) alerts.notifyOthers(community.memberActors(id), actor, "EVENT",
                    "모임 일정 등록 · " + title + (created > 1 ? " 외 " + (created - 1) + "회" : ""), id, null);
        });
    }

    // A single occurrence can change; linked recruitment stays authoritative.
    public ClubCommunity editEvent(long id, long eventId, String actor, EventInput input) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            Event current = event(id, eventId, actor);
            if (current.cancelled || !Instant.parse(current.startsAt).isAfter(Instant.now())) {
                throw conflict("시작 전 일정만 수정할 수 있습니다.");
            }
            if (current.guestRecruitmentId != null) {
                throw conflict("게스트 모집과 연결된 일정은 모집 관리에서 먼저 정리해 주세요.");
            }
            Instant startsAt = future(input.startsAt, "모임 일시");
            Instant endsAt = eventEnd(input.endsAt, startsAt);
            Instant deadline = input.deadline == null ? startsAt
                    : sameInstant(input.deadline, current.deadline) ? Instant.parse(current.deadline)
                    : future(input.deadline, "신청 마감");
            if (deadline.isAfter(startsAt)) throw invalid("신청 마감은 모임 시작 이전이어야 합니다.");
            String title = text(input.title, "일정 제목", 120, true);
            String venue = text(input.venue, "장소", 120, true);
            VenueInfo venueInfo = venue(input.venueInfo, venue);
            EventType type = input.type == null ? current.type : input.type;
            if (type == EventType.EXCHANGE) throw invalid("교류전 일정 유형은 더 이상 등록할 수 없습니다.");
            int capacity = number(input.capacity == null ? 999 : input.capacity, 1, 999, "참가 정원");
            if (capacity < current.attendees) throw conflict("정원은 이미 확정된 참가 인원보다 작을 수 없습니다.");
            int fee = number(input.fee == null ? 0 : input.fee, 0, 10_000_000, "참가비");
            if (community.scheduledOccurrence(id, title, venue, utc(startsAt))
                    .filter(other -> other.id != eventId).isPresent()) {
                throw conflict("같은 제목과 장소로 시작 시간이 겹치는 일정이 있습니다.");
            }
            community.editEvent(eventId, title, utc(startsAt), endsAt == null ? null : utc(endsAt),
                    venue, type, utc(deadline), capacity, fee, venueInfo);
            alerts.notifyOthers(community.memberActors(id), actor, "EVENT", "모임 일정 변경 · " + title, id, null);
            fillFromWaitlist(id, eventId);
        });
    }

    private static boolean sameInstant(String first, String second) {
        try {
            return java.time.OffsetDateTime.parse(first).toInstant().equals(Instant.parse(second));
        } catch (java.time.DateTimeException error) { return false; }
    }

    private static Instant eventEnd(String value, Instant start) {
        if (value == null) return null; // Existing clients and legacy rows have no end time.
        Instant end = future(value, "종료 일시");
        if (!end.isAfter(start)) throw invalid("종료 일시는 시작 일시 이후여야 합니다.");
        return end;
    }

    public ClubCommunity cancelEvent(long id, long eventId, String actor) {
        return change(id, actor, () -> {
            requireManager(id, actor);
            Event event = event(id, eventId, actor);
            if (event.cancelled) return;
            if (!Instant.parse(event.startsAt).isAfter(Instant.now())) throw conflict("이미 시작한 일정입니다.");
            List<String> members = community.memberActors(id);
            alerts.notifyOthers(members, actor, "EVENT_CANCELLED", "모임 일정 취소 · " + event.title, id, null);
            cancel(id, event, actor, members);
            matches.syncClub(id);
        });
    }

    private void cancel(long id, Event event, String actor, List<String> members) {
        if (event.guestRecruitmentId != null) {
            var guests = applications.unresolvedActors(event.guestRecruitmentId, true);
            guests.removeAll(members);
            alerts.notifyOthers(guests, actor, "RECRUITMENT", "연결된 일정 취소 · " + event.title,
                    id, event.guestRecruitmentId);
        }
        community.cancelEvent(event);
        if (event.guestRecruitmentId != null) applications.cancelApplications(event.guestRecruitmentId, true);
    }

    public ClubCommunity attend(long id, long eventId, String actor, boolean attending) {
        return change(id, actor, () -> {
            if (!isMember(status(id, actor))) throw forbidden("동호회 회원만 참가 여부를 변경할 수 있습니다.");
            Event event = event(id, eventId, actor);
            if (event.cancelled || !Instant.parse(attending ? event.deadline : event.startsAt).isAfter(Instant.now())) {
                throw conflict("참가를 변경할 수 없는 일정입니다.");
            }
            if (event.guest) throw conflict("게스트로 승인된 참가는 모집 글에서 관리해 주세요.");
            if (event.attending == attending) return;
            if (attending && event.capacity != null && event.attendees >= event.capacity) throw conflict("일정 정원이 찼습니다.");
            community.setAttendance(eventId, actor, attending);
            if (attending) {
                community.leaveWaitlist(eventId, actor);
            } else {
                matches.syncClub(id);
                fillFromWaitlist(id, eventId);
            }
        });
    }

    public ClubCommunity waitFor(long id, long eventId, String actor, boolean waiting) {
        return change(id, actor, () -> {
            if (!isMember(status(id, actor))) throw forbidden("동호회 회원만 대기를 신청할 수 있습니다.");
            Event event = event(id, eventId, actor);
            if (event.cancelled || !Instant.parse(waiting ? event.deadline : event.startsAt).isAfter(Instant.now())) {
                throw conflict("대기를 변경할 수 없는 일정입니다.");
            }
            if (waiting == event.waitingPosition > 0) return;
            if (!waiting) {
                community.leaveWaitlist(eventId, actor);
                return;
            }
            if (event.attending) throw conflict("이미 참가하는 일정입니다.");
            if (event.capacity == null || event.attendees < event.capacity) throw conflict("빈자리가 있습니다. 참석을 신청해 주세요.");
            community.joinWaitlist(eventId, actor);
        });
    }

    /** Confirms waiting members in order while places are free. The club must be locked. */
    void fillFromWaitlist(long id, long eventId) {
        Event event = event(id, eventId, null);
        if (event.cancelled || !Instant.parse(event.deadline).isAfter(Instant.now())) return;
        int free = event.capacity == null ? Integer.MAX_VALUE : event.capacity - event.attendees;
        if (free <= 0) return;
        for (String actor : community.waiting(eventId, free)) {
            community.leaveWaitlist(eventId, actor);
            community.setAttendance(eventId, actor, true);
            alerts.send(actor, "EVENT", "대기하던 일정 참석 확정 · " + event.title, id, null);
        }
    }

    private void fillFromWaitlists(long id) {
        for (long eventId : community.waitedEvents(id)) fillFromWaitlist(id, eventId);
    }

    public List<String> memberActors(long clubId) {
        return community.memberActors(clubId);
    }

    public List<CheckIn> checkIns(long id, long eventId, String actor) {
        Event event = event(id, eventId, actor);
        boolean owner = manages(id, actor);
        if (!owner && !event.attending) throw forbidden("참가자나 운영진만 출석 기록을 확인할 수 있습니다.");
        return community.checkIns(eventId, actor, owner);
    }

    public List<CheckIn> checkIn(long id, long eventId, String actor, String key, CheckInStatus status) {
        if (status == null) throw invalid("출석 상태를 선택해 주세요.");
        return transactions.execute(transaction -> {
            lockClub(id);
            requireManager(id, actor);
            requireOpen(id);
            Event event = event(id, eventId, actor);
            if (event.cancelled || Instant.parse(event.startsAt).isAfter(Instant.now())) {
                throw conflict("진행 중이거나 종료된 일정에서 출석을 기록할 수 있습니다.");
            }
            String participant = community.checkInActor(eventId, key).orElseThrow(() -> missing("참가자를 찾을 수 없습니다."));
            community.saveCheckIn(eventId, participant, status);
            return community.checkIns(eventId, actor, true);
        });
    }

    Event event(long clubId, long eventId, String actor) {
        return community.event(clubId, eventId, actor).orElseThrow(() -> missing("모임 일정을 찾을 수 없습니다."));
    }

    void lockClub(long id) {
        if (!clubs.lock(id)) throw missing("동호회를 찾을 수 없습니다.");
    }

    void requireOpen(long id) {
        if (clubs.closed(id)) throw conflict("운영이 종료된 동호회입니다.");
    }

    private ClubCommunity change(long id, String actor, Runnable action) {
        return changeAny(id, actor, () -> {
            requireOpen(id);
            action.run();
        });
    }

    private ClubCommunity changeAny(long id, String actor, Runnable action) {
        return transactions.execute(transaction -> {
            lockClub(id);
            action.run();
            return view(id, actor);
        });
    }

    Membership status(long id, String actor) {
        if (actor == null) return Membership.NONE;
        if (actor.equals(clubs.owner(id).orElse(null))) return Membership.OWNER;
        return community.membership(id, actor);
    }

    static boolean isMember(Membership status) {
        return status == Membership.OWNER || status == Membership.MEMBER;
    }

    /** The owner or one of the staff. */
    boolean manages(long id, String actor) {
        return actor != null && (status(id, actor) == Membership.OWNER || community.isStaff(id, actor));
    }

    void requireManager(long id, String actor) {
        if (!manages(id, actor)) throw forbidden("동호회 운영자나 운영진만 처리할 수 있습니다.");
    }

    /** Returns whether this member may also moderate. */
    boolean requireMember(long id, String actor) {
        if (!isMember(status(id, actor))) throw forbidden("동호회 회원만 이용할 수 있습니다.");
        return manages(id, actor);
    }

    void requireOwner(long id, String actor) {
        if (actor == null || !actor.equals(clubs.owner(id).orElse(null))) throw forbidden("동호회 운영자만 처리할 수 있습니다.");
    }

    private static LocalDateTime utc(Instant time) {
        return LocalDateTime.ofInstant(time, ZoneOffset.UTC);
    }
}
