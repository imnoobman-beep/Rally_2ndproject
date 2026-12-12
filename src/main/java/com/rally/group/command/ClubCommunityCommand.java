package com.rally.group.command;

import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dao.ClubDao;
import com.rally.group.dto.ClubCommunity;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.ClubDto;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.util.List;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class ClubCommunityCommand {
    private final ClubDao clubs;
    private final ClubCommunityDao community;
    private final TransactionTemplate transactions;

    public ClubCommunityCommand(ClubDao clubs, ClubCommunityDao community,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.clubs = clubs;
        this.community = community;
        this.transactions = transactions;
    }

    public List<ClubDto> mine(String actor) {
        return clubs.mine(actor);
    }

    public ClubDto create(String actor, String name, String region, String venue, String schedule, String description) {
        return clubs.create(actor, text(name, "이름", 120), text(region, "활동 지역", 120),
                text(venue, "주 이용 구장", 120), text(schedule, "정기 모임 안내", 120),
                description == null || description.isBlank() ? "" : text(description, "소개", 1000));
    }

    public ClubCommunity view(long id, String actor) {
        if (clubs.find(id).isEmpty()) throw missing("동호회를 찾을 수 없습니다.");
        Membership status = status(id, actor);
        boolean member = isMember(status);
        return new ClubCommunity(actor != null, status,
                status == Membership.OWNER ? community.pending(id) : List.of(),
                member ? community.notices(id) : List.of(),
                member ? community.events(id, actor) : List.of());
    }

    public ClubCommunity join(long id, String actor) {
        return change(id, actor, () -> {
            Membership status = status(id, actor);
            if (status == Membership.PENDING) return;
            if (status != Membership.NONE) throw conflict("가입을 신청할 수 없는 상태입니다.");
            community.join(id, actor);
        });
    }

    public ClubCommunity leave(long id, String actor) {
        return change(id, actor, () -> {
            Membership status = status(id, actor);
            if (status != Membership.PENDING && status != Membership.MEMBER) {
                throw conflict("취소할 가입 신청이나 멤버십이 없습니다.");
            }
            community.leave(id, actor);
        });
    }

    public ClubCommunity decide(long id, long memberId, String actor, boolean approve) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            if (!community.decide(id, memberId, approve ? Membership.MEMBER : Membership.REJECTED)) {
                throw conflict("처리할 수 있는 가입 신청이 없습니다.");
            }
        });
    }

    public ClubCommunity addNotice(long id, String actor, String title, String body) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            community.addNotice(id, text(title, "제목", 120), text(body, "내용", 1000));
        });
    }

    public ClubCommunity addEvent(long id, String actor, String title, String when, String venue) {
        return change(id, actor, () -> {
            requireOwner(id, actor);
            community.addEvent(id, text(title, "일정 제목", 120), futureDate(when), text(venue, "장소", 120));
        });
    }

    public ClubCommunity attend(long id, long eventId, String actor, boolean attending) {
        return change(id, actor, () -> {
            if (!isMember(status(id, actor))) throw forbidden("동호회 회원만 참석 여부를 변경할 수 있습니다.");
            LocalDateTime startsAt = community.eventStart(id, eventId)
                    .orElseThrow(() -> missing("모임 일정을 찾을 수 없습니다."));
            if (!startsAt.toInstant(ZoneOffset.UTC).isAfter(Instant.now())) throw conflict("이미 시작한 일정입니다.");
            community.setAttendance(eventId, actor, attending);
        });
    }

    private ClubCommunity change(long id, String actor, Runnable action) {
        return transactions.execute(transaction -> {
            if (!clubs.lock(id)) throw missing("동호회를 찾을 수 없습니다.");
            action.run();
            return view(id, actor);
        });
    }

    private Membership status(long id, String actor) {
        if (actor == null) return Membership.NONE;
        return clubs.isOwner(id, actor) ? Membership.OWNER : community.membership(id, actor);
    }

    private boolean isMember(Membership status) {
        return status == Membership.OWNER || status == Membership.MEMBER;
    }

    private void requireOwner(long id, String actor) {
        if (!clubs.isOwner(id, actor)) throw forbidden("동호회 운영자만 처리할 수 있습니다.");
    }

    private LocalDateTime futureDate(String value) {
        if (value != null) {
            try {
                Instant time = OffsetDateTime.parse(value).toInstant();
                if (time.isAfter(Instant.now()) && !time.isAfter(Instant.parse("9999-12-31T23:59:59.999Z"))) {
                    return LocalDateTime.ofInstant(time, ZoneOffset.UTC);
                }
            } catch (DateTimeParseException ignored) {
                // 입력 형식이 잘못되면 같은 일시 안내를 보낸다.
            }
        }
        throw new GroupActionException(HttpStatus.BAD_REQUEST, "시간대가 포함된 미래 일시를 입력해 주세요.");
    }

    private String text(String value, String label, int limit) {
        if (value == null || value.isBlank() || value.strip().length() > limit) {
            throw new GroupActionException(HttpStatus.BAD_REQUEST, label + "은(는) 1~" + limit + "자여야 합니다.");
        }
        return value.strip();
    }

    private GroupActionException conflict(String message) {
        return new GroupActionException(HttpStatus.CONFLICT, message);
    }

    private GroupActionException missing(String message) {
        return new GroupActionException(HttpStatus.NOT_FOUND, message);
    }

    private GroupActionException forbidden(String message) {
        return new GroupActionException(HttpStatus.FORBIDDEN, message);
    }
}
