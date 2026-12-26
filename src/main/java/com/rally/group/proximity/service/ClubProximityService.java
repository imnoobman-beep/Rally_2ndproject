package com.rally.group.proximity.service;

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
    private final ClubProximityDao dao;
    private final TransactionTemplate transactions;
    private final Clock clock;
    private final SecureRandom random = new SecureRandom();

    @Autowired
    public ClubProximityService(ClubProximityDao dao,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this(dao, transactions, Clock.systemUTC());
    }

    public ClubProximityService(ClubProximityDao dao, TransactionTemplate transactions, Clock clock) {
        this.dao = dao;
        this.transactions = transactions;
        this.clock = clock;
    }

    public Setting setting(String actor) {
        return new Setting(dao.enabled(actor));
    }

    // 켜는 것이 근접 인식 동의를 의미한다. 끄면 이 계정의 모든 휴대전화에서 참여가 끝난다.
    public Setting change(String actor, Setting input) {
        if (input == null || input.enabled == null) throw invalid("켜기 또는 끄기를 선택해 주세요.");
        return transactions.execute(tx -> {
            dao.saveSetting(actor, input.enabled);
            if (!input.enabled) dao.stopActive(actor, clock.millis());
            return new Setting(input.enabled);
        });
    }

    // 계정마다 활성 토큰은 하나다. 다른 휴대전화에서 시작하면 이전 토큰은 만료 처리한다.
    public Lease start(String actor) {
        return transactions.execute(tx -> {
            if (!dao.lockSetting(actor) || !dao.enabled(actor)) throw conflict("함께 운동하기가 꺼져 있습니다.");
            long now = clock.millis();
            dao.stopActive(actor, now);
            String token;
            do { token = randomToken(); } while (dao.lease(token).isPresent());
            LeaseRow row = new LeaseRow(token, actor, now, now + LEASE_MS, null);
            dao.insertLease(row);
            return new Lease(token, now, row.expiresAtMs);
        });
    }

    // 설정을 끈 회원도 자신의 토큰을 중지할 수 있다. 다른 사람의 토큰은 중지할 수 없다.
    public void stop(String actor, String token) {
        transactions.executeWithoutResult(tx -> dao.stop(ownLease(actor, token).token, clock.millis()));
    }

    // 참여 중이 아닌 상대나 알 수 없는 토큰은 이름/회원 정보 없이 거절한다.
    public Eligibility checkPeer(String actor, TokenInput input) {
        if (input == null) throw invalid("식별 토큰이 필요합니다.");
        long now = clock.millis();
        LeaseRow own = ownLease(actor, input.ownToken);
        if (!own.active(now)) throw conflict("근접 인식 참여 시간이 만료되었습니다.");
        LeaseRow peer = tokenFormat(input.peerToken) ? dao.lease(input.peerToken).orElse(null) : null;
        if (peer == null || peer.actor.equals(actor) || !peer.active(now) || !dao.enabled(peer.actor)) {
            return new Eligibility(false, 0);
        }
        Eligibility result = new Eligibility(true, Math.min(own.activeUntil(), peer.activeUntil()));
        result.peer = dao.peer(actor, peer.actor);
        return result;
    }

    public void requireActive(String actor, String token) {
        if (!ownLease(actor, token).active(clock.millis()))
            throw conflict("근접 인식 참여 시간이 만료되었습니다.");
    }

    public ObservationResult observe(String actor, ObservationInput input) {
        if (input == null || input.startedAtMs == null || input.endedAtMs == null)
            throw invalid("근접 시작·종료 시각이 필요합니다.");
        long start = input.startedAtMs, end = input.endedAtMs;
        if (start <= 0 || end < start || end - start < MIN_OVERLAP_MS)
            throw invalid("최소 근접 시간은 10초입니다.");

        return transactions.execute(tx -> {
            // 두 참여 토큰의 행 잠금으로 서로의 동시 제출, 중지 및 매칭을 직렬화한다.
            // 조회보다 먼저 잠가야 상대가 방금 저장한 관측이 보인다.
            if (tokenFormat(input.ownToken) && tokenFormat(input.peerToken)) dao.lockLeases(input.ownToken, input.peerToken);
            LeaseRow own = ownLease(actor, input.ownToken);
            LeaseRow peer = tokenFormat(input.peerToken) ? dao.lease(input.peerToken).orElse(null) : null;
            if (peer == null || peer.actor.equals(actor))
                throw forbidden("함께 운동하기를 켠 회원만 기록할 수 있습니다.");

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

            if (dao.overlapsObservation(own.token, peer.token, start, end)) {
                throw conflict("이미 저장된 동일 방향 관측 시간과 겹칩니다.");
            }

            ObservationRow saved = dao.saveObservation(own.token, peer.token, start, end);
            // Each direction contains disjoint intervals. Match every reciprocal
            // intersection, not just one; a long observation may cover several short ones.
            for (ObservationRow other : dao.reverseAll(own.token, peer.token, saved)) {
                long sharedStart = Math.max(saved.startedAtMs, other.startedAtMs);
                long sharedEnd = Math.min(saved.endedAtMs, other.endedAtMs);
                if (sharedEnd - sharedStart >= MIN_OVERLAP_MS) {
                    dao.insertActivity(saved.id, other.id, sharedStart, sharedEnd);
                }
            }
            return new ObservationResult(saved.id, dao.matched(saved.id));
        });
    }

    public List<Activity> history(String actor) {
        return history(actor, null, null);
    }

    public List<Activity> history(String actor, Long fromMs, Long toMs) {
        validateDay(fromMs, toMs);
        return fromMs == null ? dao.history(actor) : dao.history(actor, fromMs, toMs);
    }

    public DayHistory dayHistory(String actor, Long fromMs, Long toMs) {
        if (fromMs == null || toMs == null) throw invalid("조회 날짜를 선택해 주세요.");
        validateDay(fromMs, toMs);
        return new DayHistory(dao.history(actor, fromMs, toMs), dao.observationCounts(actor, fromMs, toMs));
    }

    private static void validateDay(Long fromMs, Long toMs) {
        if ((fromMs == null) != (toMs == null) || (fromMs != null &&
                (fromMs <= 0 || toMs <= fromMs || toMs - fromMs > 26 * 60 * 60 * 1000L)))
            throw invalid("조회 기간은 하루 단위로 입력해 주세요.");
    }

    private LeaseRow ownLease(String actor, String token) {
        LeaseRow row = tokenFormat(token) ? dao.lease(token).orElse(null) : null;
        if (row == null || !row.actor.equals(actor)) throw forbidden("본인의 참여 토큰만 사용할 수 있습니다.");
        return row;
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
