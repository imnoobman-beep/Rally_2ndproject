package com.rally.group.command;

import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dao.ClubDao;
import org.springframework.http.HttpStatus;
import com.rally.group.dao.RecruitmentApplicationDao;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.transaction.support.TransactionTemplate;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.CreateRequest;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;

@Service
public class RecruitmentCommand {
    private final RecruitmentDao dao;

    private final RecruitmentApplicationDao applications;
    private final TransactionTemplate transactions;
    private final ClubDao clubs;

    public RecruitmentCommand(RecruitmentDao dao, RecruitmentApplicationDao applications, ClubDao clubs,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.applications = applications;
        this.transactions = transactions;
        this.dao = dao;
        this.clubs = clubs;
    }

    public List<RecruitmentDto> list() {
        return dao.findAll();
    }

    public Optional<RecruitmentDto> find(long id) {
        return dao.findById(id);
    }

    public RecruitmentDto create(CreateRequest request, String actor) {
        String title = requiredText(request.title, 120, "제목");
        String location = requiredText(request.location, 120, "장소");
        if (request.type == null) {
            throw new IllegalArgumentException("모집 유형을 선택해 주세요.");
        }
        if (request.capacity == null || request.capacity < 1 || request.capacity > 999) {
            throw new IllegalArgumentException("모집 인원은 1명부터 999명까지 입력할 수 있습니다.");
        }
        String description = request.description == null ? "" : request.description.strip();
        if (description.length() > 1000) {
            throw new IllegalArgumentException("설명은 1000자 이하여야 합니다.");
        }
        Instant startsAt = parseStartsAt(request.startsAt);
        if (!startsAt.isAfter(Instant.now()) || startsAt.isAfter(Instant.parse("9999-12-31T23:59:59.999Z"))) {
            throw new IllegalArgumentException("유효한 미래 모임 일시를 입력해 주세요.");
        }
        LocalDateTime startsAtUtc = LocalDateTime.ofInstant(startsAt, ZoneOffset.UTC);
        long id = transactions.execute(transaction -> {
            if (request.clubId != null && !clubs.isOwner(request.clubId, actor)) {
                throw new GroupActionException(HttpStatus.FORBIDDEN, "동호회 운영자만 동호회 모집 글을 올릴 수 있습니다.");
            }
            long postId = dao.insert(title, request.type, startsAtUtc, location, request.capacity, description);
            if (actor != null) applications.addOwner(postId, actor);
            if (request.clubId != null) clubs.linkRecruitment(request.clubId, postId);
            return postId;
        });
        return new RecruitmentDto(id, title, request.type, startsAt.toString(),
                location, request.capacity, description);
    }

    private static String requiredText(String text, int maxLength, String label) {
        if (text == null || text.isBlank() || text.strip().length() > maxLength) {
            throw new IllegalArgumentException(label + "은(는) 1~" + maxLength + "자여야 합니다.");
        }
        return text.strip();
    }

    private static Instant parseStartsAt(String value) {
        if (value != null) {
            try {
                return OffsetDateTime.parse(value).toInstant().truncatedTo(ChronoUnit.MILLIS);
            } catch (DateTimeParseException ignored) {
                // 같은 날짜 형식 안내를 반환한다.
            }
        }
        throw new IllegalArgumentException("시간대가 포함된 모임 일시를 입력해 주세요.");
    }
}
