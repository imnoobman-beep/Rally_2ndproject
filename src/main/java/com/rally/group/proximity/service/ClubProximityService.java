package com.rally.group.proximity.service;

import com.rally.group.dao.ClubDao;
import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.exception.GroupActionException;
import com.rally.group.proximity.dao.ClubProximityDao;
import com.rally.group.proximity.dao.ClubProximityDao.LeaseRow;
import com.rally.group.proximity.dao.ClubProximityDao.ObservationRow;
import com.rally.group.proximity.dto.ClubProximity.*;
import java.security.SecureRandom;
import java.time.Clock;
import java.util.List;
import java.util.Locale;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class ClubProximityService {
    public static final long LEASE_MS = 2 * 60 * 60 * 1000L;
    public static final long MIN_OVERLAP_MS = 10_000L;
    private static final long UPLOAD_GRACE_MS = 10 * 60 * 1000L;
    private static final long MAX_FUTURE_SKEW_MS = 2_000L;
    private final ClubDao clubs;
    private final ClubCommunityDao community;
    private final ClubProximityDao dao;
    private final TransactionTemplate transactions;
    private final Clock clock;
    private final SecureRandom random = new SecureRandom();

    @Autowired
    public ClubProximityService(ClubDao clubs, ClubCommunityDao community, ClubProximityDao dao,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this(clubs, community, dao, transactions, Clock.systemUTC());
    }

    public ClubProximityService(ClubDao clubs, ClubCommunityDao community, ClubProximityDao dao,
            TransactionTemplate transactions, Clock clock) {
        this.clubs = clubs;
        this.community = community;
        this.dao = dao;
        this.transactions = transactions;
        this.clock = clock;
    }

    // 시작 버튼이 동의를 의미한다. 한 동호회에서 내 기존 활성 토큰은 만료 처리한다.
    public Lease start(long clubId, String actor) {
        return transactions.execute(tx -> {
            lockMember(clubId, actor);
            if (clubs.closed(clubId)) throw conflict("운영이 종료된 동호회입니다.");
            long now = clock.millis();
            dao.stopActive(clubId, actor, now);
            String token;
            do { token = randomToken(); } while (dao.lease(token).isPresent());
            LeaseRow row = new LeaseRow(token, clubId, actor, now, now + LEASE_MS, null);
            dao.insertLease(row);
            return new Lease(token, now, row.expiresAtMs);
        });
    }

    // 해지한 회원도 자신의 토큰을 중지할 수 있다. 다른 사람의 토큰은 중지할 수 없다.
    public void stop(long clubId, String actor, String token) {
        transactions.executeWithoutResult(tx -> {
            lockClub(clubId);
            LeaseRow own = ownLease(clubId, actor, token);
            dao.stop(own.token, clock.millis());
        });
    }

    // 외부 동호회 신호나 알 수 없는 토큰은 이름/회원 정보 없이 거절한다.
    public Eligibility checkPeer(long clubId, String actor, TokenInput input) {
        if (input == null) throw invalid("식별 토큰이 필요합니다.");
        String[] found = new String[1];
        Eligibility result = transactions.execute(tx -> {
            lockMember(clubId, actor);
            long now = clock.millis();
            LeaseRow own = ownLease(clubId, actor, input.ownToken);
            if (!own.active(now)) throw conflict("근접 인식 참여 시간이 만료되었습니다.");
            LeaseRow peer = tokenFormat(input.peerToken) ? dao.lease(input.peerToken).orElse(null) : null;
            if (peer == null || peer.clubId != clubId || peer.actor.equals(actor)
                    || !peer.active(now) || !isMember(clubId, peer.actor)) {
                return new Eligibility(false, 0);
            }
            found[0] = peer.actor;
            return new Eligibility(true, Math.min(own.activeUntil(), peer.activeUntil()));
        });
        // Read after the club lock is released: everyone nearby asks at the same time.
        if (result.allowed) result.peer = dao.peer(actor, found[0]);
        return result;
    }

    public void requireActive(long clubId, String actor, String token) {
        transactions.executeWithoutResult(tx -> {
            lockMember(clubId, actor);
            if (!ownLease(clubId, actor, token).active(clock.millis()))
                throw conflict("근접 인식 참여 시간이 만료되었습니다.");
        });
    }

    public ObservationResult observe(long clubId, String actor, ObservationInput input) {
        if (input == null || input.startedAtMs == null || input.endedAtMs == null)
            throw invalid("근접 시작·종료 시각이 필요합니다.");
        long start = input.startedAtMs, end = input.endedAtMs;
        if (start <= 0 || end < start || end - start < MIN_OVERLAP_MS)
            throw invalid("최소 근접 시간은 10초입니다.");

        return transactions.execute(tx -> {
            // 동호회 행 잠금으로 이 동호회의 동시 제출, 중지, 회원 변경 및 매칭을 직렬화한다.
            lockMember(clubId, actor);
            LeaseRow own = ownLease(clubId, actor, input.ownToken);
            LeaseRow peer = tokenFormat(input.peerToken) ? dao.lease(input.peerToken).orElse(null) : null;
            if (peer == null || peer.clubId != clubId || peer.actor.equals(actor) || !isMember(clubId, peer.actor))
                throw forbidden("같은 동호회의 승인 회원만 기록할 수 있습니다.");

            // 동일 요청이 이미 저장되었다면 늦게 재시도해도 같은 ID를 반환한다.
            ObservationRow existing = dao.existingObservation(own.token, peer.token, start, end).orElse(null);
            if (existing != null) return new ObservationResult(existing.id, dao.matched(existing.id));

            long now = clock.millis();
            if (start < Math.max(own.issuedAtMs, peer.issuedAtMs)
                    || end > Math.min(own.activeUntil(), peer.activeUntil())
                    || end > now + MAX_FUTURE_SKEW_MS
                    || end < now - UPLOAD_GRACE_MS) {
                throw conflict("관측 시간이 양쪽의 참여 유효 시간 또는 전송 허용 범위를 벗어났습니다.");
            }

            if (dao.overlapsObservation(clubId, own.token, peer.token, start, end)) {
                throw conflict("이미 저장된 동일 방향 관측 시간과 겹칩니다.");
            }

            ObservationRow saved = dao.saveObservation(clubId, own.token, peer.token, start, end);
            // Each direction contains disjoint intervals. Match every reciprocal
            // intersection, not just one; a long observation may cover several short ones.
            for (ObservationRow other : dao.reverseAll(clubId, own.token, peer.token, saved)) {
                long sharedStart = Math.max(saved.startedAtMs, other.startedAtMs);
                long sharedEnd = Math.min(saved.endedAtMs, other.endedAtMs);
                if (sharedEnd - sharedStart >= MIN_OVERLAP_MS) {
                    dao.insertActivity(clubId, saved.id, other.id, sharedStart, sharedEnd);
                }
            }
            return new ObservationResult(saved.id, dao.matched(saved.id));
        });
    }

    public List<Activity> history(long clubId, String actor) {
        return history(clubId, actor, null, null);
    }

    public List<Activity> history(long clubId, String actor, Long fromMs, Long toMs) {
        validateDay(fromMs, toMs);
        return transactions.execute(tx -> {
            lockMember(clubId, actor);
            return fromMs == null ? dao.history(clubId, actor) : dao.history(clubId, actor, fromMs, toMs);
        });
    }

    public DayHistory dayHistory(long clubId, String actor, Long fromMs, Long toMs) {
        if (fromMs == null || toMs == null) throw invalid("조회 날짜를 선택해 주세요.");
        validateDay(fromMs, toMs);
        return transactions.execute(tx -> {
            lockMember(clubId, actor);
            return new DayHistory(dao.history(clubId, actor, fromMs, toMs),
                    dao.observationCounts(clubId, actor, fromMs, toMs));
        });
    }

    private static void validateDay(Long fromMs, Long toMs) {
        if ((fromMs == null) != (toMs == null) || (fromMs != null &&
                (fromMs <= 0 || toMs <= fromMs || toMs - fromMs > 26 * 60 * 60 * 1000L)))
            throw invalid("조회 기간은 하루 단위로 입력해 주세요.");
    }

    private LeaseRow ownLease(long clubId, String actor, String token) {
        LeaseRow row = tokenFormat(token) ? dao.lease(token).orElse(null) : null;
        if (row == null || row.clubId != clubId || !row.actor.equals(actor))
            throw forbidden("본인의 동호회 참여 토큰만 사용할 수 있습니다.");
        return row;
    }

    private void lockClub(long clubId) {
        if (!clubs.lock(clubId)) throw new GroupActionException(HttpStatus.NOT_FOUND, "동호회를 찾을 수 없습니다.");
    }

    private void lockMember(long clubId, String actor) {
        lockClub(clubId);
        if (!isMember(clubId, actor)) throw forbidden("승인된 동호회 회원만 이용할 수 있습니다.");
    }

    private boolean isMember(long clubId, String actor) {
        return clubs.owner(clubId).filter(actor::equals).isPresent()
                || community.membership(clubId, actor) == Membership.MEMBER;
    }

    private static boolean tokenFormat(String token) {
        return token != null && token.matches("[0-9a-f]{16}");
    }

    // BLE 광고 크기 제한 때문에 8바이트 임의 데이터 사용. 토큰 자체는 로그인 인증 수단이 아니다.
    private String randomToken() {
        byte[] bytes = new byte[8];
        random.nextBytes(bytes);
        StringBuilder hex = new StringBuilder(16);
        for (byte value : bytes) hex.append(String.format(Locale.ROOT, "%02x", value & 0xff));
        return hex.toString();
    }

    private static GroupActionException invalid(String message) {
        return new GroupActionException(HttpStatus.BAD_REQUEST, message);
    }
    private static GroupActionException forbidden(String message) {
        return new GroupActionException(HttpStatus.FORBIDDEN, message);
    }
    private static GroupActionException conflict(String message) {
        return new GroupActionException(HttpStatus.CONFLICT, message);
    }
}
