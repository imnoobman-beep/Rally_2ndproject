package com.rally.group.proximity;

import com.rally.group.exception.GroupActionException;
import com.rally.group.proximity.controller.ClubProximityController;
import com.rally.group.proximity.dao.ClubProximityDao;
import com.rally.group.proximity.dto.ClubProximity.*;
import com.rally.group.proximity.service.ClubProximityService;
import com.rally.group.security.GroupActor;
import java.lang.reflect.Proxy;
import java.security.Principal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.*;
import javax.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.support.SimpleTransactionStatus;
import org.springframework.transaction.support.TransactionCallback;
import org.springframework.transaction.support.TransactionTemplate;

/** Standalone business-rule check. Memory DAO is not a substitute for a MySQL integration test. */
public final class ClubProximityCheck {
    private static int checks;
    private static final String A = "user:a", B = "user:b", C = "user:c";
    private static final long BASE = 1_800_000_000_000L;

    private static void equal(Object expected, Object actual) {
        if (!Objects.equals(expected, actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
        checks++;
    }
    private static void denied(HttpStatus expected, Runnable callable) {
        try { callable.run(); }
        catch (GroupActionException error) { equal(expected, error.status); return; }
        throw new AssertionError("Expected " + expected);
    }
    private static class TestClock extends Clock {
        long now = BASE;
        @Override public Instant instant() { return Instant.ofEpochMilli(now); }
        @Override public ZoneId getZone() { return ZoneOffset.UTC; }
        @Override public Clock withZone(ZoneId zone) { return this; }
    }
    private static class MemoryDao extends ClubProximityDao {
        final Set<String> on = new HashSet<>(), known = new HashSet<>();
        final Map<String, LeaseRow> leases = new HashMap<>();
        final List<Obs> observations = new ArrayList<>();
        final List<Pair> pairs = new ArrayList<>();
        MemoryDao() { super(null); }
        static class Obs {
            final String own, peer; final ObservationRow row;
            Obs(String own, String peer, ObservationRow row) {
                this.own = own; this.peer = peer; this.row = row;
            }
        }
        static class Pair {
            final long id, first, second, start, end;
            Pair(long id, long first, long second, long start, long end) {
                this.id = id; this.first = first; this.second = second; this.start = start; this.end = end;
            }
        }
        @Override public Optional<LeaseRow> lease(String token) { return Optional.ofNullable(leases.get(token)); }
        @Override public boolean enabled(String actor) { return on.contains(actor); }
        @Override public boolean lockSetting(String actor) { return known.contains(actor); }
        @Override public void saveSetting(String actor, boolean enabled) {
            known.add(actor);
            if (enabled) on.add(actor); else on.remove(actor);
        }
        @Override public void lockLeases(String first, String second) { }
        @Override public void stopActive(String actor, long now) {
            new ArrayList<>(leases.values()).stream().filter(l -> l.actor.equals(actor)
                    && l.active(now)).forEach(l -> stop(l.token, now));
        }
        @Override public void insertLease(LeaseRow row) { leases.put(row.token, row); }
        @Override public void stop(String token, long now) {
            LeaseRow l = leases.get(token);
            if (l.stoppedAtMs == null) leases.put(token, new LeaseRow(token, l.actor,
                    l.issuedAtMs, l.expiresAtMs, Math.min(now, l.expiresAtMs)));
        }
        @Override public Optional<ObservationRow> existingObservation(String own, String peer, long start, long end) {
            return observations.stream().filter(o -> o.own.equals(own) && o.peer.equals(peer)
                    && o.row.startedAtMs == start && o.row.endedAtMs == end).map(o -> o.row).findFirst();
        }
        @Override public boolean overlapsObservation(String own, String peer, long start, long end) {
            return observations.stream().anyMatch(o -> o.own.equals(own) && o.peer.equals(peer)
                    && o.row.startedAtMs < end && o.row.endedAtMs > start);
        }
        @Override public ObservationRow saveObservation(String own, String peer, long start, long end) {
            return existingObservation(own, peer, start, end).orElseGet(() -> {
                ObservationRow row = new ObservationRow(observations.size() + 1, start, end);
                observations.add(new Obs(own, peer, row));
                return row;
            });
        }
        @Override public Peer peer(String actor, String peerActor) {
            Peer peer = new Peer();
            peer.key = peerActor;
            return peer;
        }
        @Override public boolean matched(long id) {
            return pairs.stream().anyMatch(p -> p.first == id || p.second == id);
        }
        @Override public List<ObservationRow> reverseAll(String own, String peer, ObservationRow row) {
            return observations.stream().filter(o -> o.own.equals(peer) && o.peer.equals(own)
                    && overlap(o.row, row) >= 10_000L)
                    .map(o -> o.row).collect(java.util.stream.Collectors.toList());
        }
        private long overlap(ObservationRow a, ObservationRow b) {
            return Math.min(a.endedAtMs, b.endedAtMs) - Math.max(a.startedAtMs, b.startedAtMs);
        }
        @Override public void insertActivity(long first, long second, long start, long end) {
            long a = Math.min(first, second), b = Math.max(first, second);
            if (pairs.stream().noneMatch(p -> p.first == a && p.second == b))
                pairs.add(new Pair(pairs.size() + 1, a, b, start, end));
        }
        @Override public List<Activity> history(String actor) {
            List<Activity> rows = new ArrayList<>();
            for (Pair p : pairs) {
                Obs o = observations.get((int)p.first - 1);
                String own = leases.get(o.own).actor, peer = leases.get(o.peer).actor;
                if ((actor.equals(own) || actor.equals(peer))) {
                    String participant = actor.equals(own) ? peer : own;
                    rows.add(new Activity(p.id, participant, participant.substring("user:".length()), p.start, p.end));
                }
            }
            return rows;
        }
        @Override public List<Activity> history(String actor, long from, long to) {
            return history(actor).stream().filter(a -> a.startedAtMs < to && a.endedAtMs > from)
                    .collect(java.util.stream.Collectors.toList());
        }
        @Override public ObservationCounts observationCounts(String actor, long from, long to) {
            List<Obs> own = observations.stream().filter(o -> leases.get(o.own).actor.equals(actor)
                    && o.row.startedAtMs < to && o.row.endedAtMs > from).collect(java.util.stream.Collectors.toList());
            long matched = own.stream().filter(o -> matched(o.row.id)).count();
            return new ObservationCounts(matched, own.size() - matched);
        }
    }

    private static TokenInput pair(String own, String peer) {
        TokenInput i = new TokenInput(); i.ownToken = own; i.peerToken = peer; return i;
    }
    private static ObservationInput obs(String own, String peer, long start, long end) {
        ObservationInput i = new ObservationInput();
        i.ownToken = own; i.peerToken = peer; i.startedAtMs = start; i.endedAtMs = end;
        return i;
    }
    private static HttpServletRequest request(String user) {
        return (HttpServletRequest) Proxy.newProxyInstance(HttpServletRequest.class.getClassLoader(),
                new Class<?>[]{HttpServletRequest.class}, (proxy, method, args) -> {
                    if ("getUserPrincipal".equals(method.getName())) return user == null ? null : (Principal) () -> user;
                    return null;
                });
    }

    public static void main(String[] args) {
        TestClock clock = new TestClock();
        MemoryDao dao = new MemoryDao();
        TransactionTemplate transactions = new TransactionTemplate() {
            @Override public <T> T execute(TransactionCallback<T> callback) {
                return callback.doInTransaction(new SimpleTransactionStatus());
            }
        };
        ClubProximityService service = new ClubProximityService(dao, transactions, clock);
        ClubProximityController ctrl = new ClubProximityController(service, new GroupActor());
        denied(HttpStatus.UNAUTHORIZED, () -> ctrl.start(request(null)));
        denied(HttpStatus.UNAUTHORIZED, () -> ctrl.setting(request(null)));
        denied(HttpStatus.UNAUTHORIZED, () -> ctrl.change(new Setting(true), request(null)));
        denied(HttpStatus.BAD_REQUEST, () -> service.change(A, new Setting()));
        denied(HttpStatus.CONFLICT, () -> service.start(A)); // never turned on
        equal(false, ctrl.setting(request("a")).enabled);
        for (String actor : List.of(A, B, C)) equal(true, service.change(actor, new Setting(true)).enabled);
        equal(true, ctrl.setting(request("a")).enabled);
        equal(false, service.setting("user:d").enabled);
        Lease a = ctrl.start(request("a"));
        Lease b = ctrl.start(request("b"));
        Lease c = service.start(C); // nothing in common with A and B except the setting
        equal(true, a.token.matches("[0-9a-f]{16}"));
        equal(false, a.token.equals(b.token));
        equal(ClubProximityService.LEASE_MS, a.expiresAtMs - a.issuedAtMs);
        equal(true, service.checkPeer(A, pair(a.token, b.token)).allowed);
        equal(B, service.checkPeer(A, pair(a.token, b.token)).peer.key);
        equal(C, service.checkPeer(A, pair(a.token, c.token)).peer.key);
        service.requireActive(A, a.token);
        denied(HttpStatus.FORBIDDEN, () -> service.requireActive(B, a.token));
        service.change(C, new Setting(false));
        equal(false, service.checkPeer(A, pair(a.token, c.token)).allowed);
        equal(null, service.checkPeer(A, pair(a.token, c.token)).peer);
        equal(false, dao.lease(c.token).orElseThrow().active(clock.now));
        denied(HttpStatus.CONFLICT, () -> service.start(C));
        equal(false, service.checkPeer(A, pair(a.token, a.token)).allowed);
        equal(false, service.checkPeer(A, pair(a.token, "ffffffffffffffff")).allowed);
        denied(HttpStatus.FORBIDDEN, () -> service.checkPeer(B, pair(a.token, b.token)));
        denied(HttpStatus.FORBIDDEN, () -> service.stop(B, a.token));

        clock.now = BASE + 45_000;
        ObservationInput first = obs(a.token, b.token, BASE + 1_000, BASE + 39_470);
        ObservationInput second = obs(b.token, a.token, BASE + 2_827, BASE + 41_269);
        denied(HttpStatus.BAD_REQUEST, () -> service.observe(A, obs(a.token, b.token, BASE, BASE + 9_999)));
        denied(HttpStatus.FORBIDDEN, () -> service.observe(A, obs(a.token, "ffffffffffffffff", BASE, BASE + 10_000)));
        denied(HttpStatus.FORBIDDEN, () -> service.observe(B, first));
        denied(HttpStatus.CONFLICT, () -> service.observe(A, obs(a.token, b.token, BASE - 1, BASE + 20_000)));
        denied(HttpStatus.CONFLICT, () -> service.observe(A, obs(a.token, b.token, BASE, BASE + 50_000)));
        ObservationResult one = service.observe(A, first);
        equal(false, one.matched);
        equal(0, service.history(A).size());
        DayHistory waiting = ctrl.dayHistory(BASE, BASE + 60_000, request("a"));
        equal(0L, waiting.observations.matched);
        equal(1L, waiting.observations.unmatched);
        equal(0L, service.dayHistory(B, BASE, BASE + 60_000).observations.unmatched);
        denied(HttpStatus.UNAUTHORIZED, () -> ctrl.dayHistory(BASE, BASE + 60_000, request(null)));
        equal(0, service.dayHistory(C, BASE, BASE + 60_000).records.size());
        equal(one.id, service.observe(A, first).id);
        equal(1, dao.observations.size());
        ObservationResult two = service.observe(B, second);
        equal(true, two.matched);
        equal(true, service.observe(A, first).matched);
        equal(two.id, service.observe(B, second).id);
        equal(2, dao.observations.size());
        equal(1, dao.pairs.size());
        Activity activity = service.history(A).get(0);
        equal("b", activity.peerName);
        equal(B, activity.peerKey);
        equal(36_643L, activity.getDurationMs());
        DayHistory confirmed = service.dayHistory(A, BASE, BASE + 60_000);
        equal(1L, confirmed.observations.matched);
        equal(0L, confirmed.observations.unmatched);
        equal(1, confirmed.records.size());
        equal("a", service.history(B).get(0).peerName);
        equal(0, service.history(C).size());

        // 중지 후에도 과거 유효 구간은 제출 가능하나 중지 이후 관측은 거절한다.
        service.stop(A, a.token);
        denied(HttpStatus.CONFLICT, () -> service.requireActive(A, a.token));
        equal(false, service.checkPeer(B, pair(b.token, a.token)).allowed);
        denied(HttpStatus.CONFLICT, () -> service.checkPeer(A, pair(a.token, b.token)));
        clock.now += 20_000;
        denied(HttpStatus.CONFLICT, () -> service.observe(B,
                obs(b.token, a.token, BASE + 44_000, BASE + 55_000)));
        denied(HttpStatus.CONFLICT, () -> service.observe(B,
                obs(b.token, a.token, BASE + 20_000, BASE + 41_000)));
        equal(1, dao.pairs.size()); // 기존 A 관측의 재매칭 방지
        equal(one.id, service.observe(A, first).id);

        Lease fresh = service.start(A);
        Lease replacement = service.start(A);
        equal(false, dao.lease(fresh.token).orElseThrow().active(clock.now));
        equal(true, dao.lease(replacement.token).orElseThrow().active(clock.now));
        service.change(B, new Setting(false));
        equal(false, service.checkPeer(A, pair(replacement.token, b.token)).allowed);
        equal(1, service.history(B).size()); // 꺼도 지난 기록은 남는다
        service.stop(B, b.token); // 끈 회원도 자신의 참여 중지는 가능
        clock.now = replacement.expiresAtMs;
        denied(HttpStatus.CONFLICT, () -> service.checkPeer(A, pair(replacement.token, b.token)));

        equal(true, service.setting(A).enabled); // 토큰이 만료되어도 설정은 유지된다
        service.change(B, new Setting(true));
        Lease edgeA = service.start(A);
        Lease edgeB = service.start(B);
        long edge = clock.now;
        clock.now += 60_000;
        service.observe(A, obs(edgeA.token, edgeB.token, edge, edge + 12_000));
        equal(false, service.observe(B,
                obs(edgeB.token, edgeA.token, edge + 3_001, edge + 15_001)).matched);
        equal(1, dao.pairs.size());
        service.observe(A, obs(edgeA.token, edgeB.token, edge + 20_000, edge + 32_000));
        equal(true, service.observe(B,
                obs(edgeB.token, edgeA.token, edge + 22_000, edge + 34_000)).matched);
        equal(2, dao.pairs.size());
        equal(10_000L, dao.pairs.get(1).end - dao.pairs.get(1).start);
        denied(HttpStatus.CONFLICT, () -> service.observe(A,
                obs(edgeA.token, edgeB.token, edge + 20_001, edge + 32_001)));
        equal(false, service.observe(A,
                obs(edgeA.token, edgeB.token, edge + 32_000, edge + 42_000)).matched);
        clock.now = edge + 700_000;
        denied(HttpStatus.CONFLICT, () -> service.observe(A,
                obs(edgeA.token, edgeB.token, edge + 50_000, edge + 60_000)));
        equal(true, service.observe(A,
                obs(edgeA.token, edgeB.token, edge + 20_000, edge + 32_000)).matched);

        // A long observation may overlap two disjoint reverse observations.
        Lease longA = service.start(A), longB = service.start(B);
        long multi = clock.now;
        clock.now += 90_000;
        service.observe(B, obs(longB.token, longA.token, multi, multi + 20_000));
        service.observe(B, obs(longB.token, longA.token, multi + 30_000, multi + 50_000));
        int previousPairs = dao.pairs.size();
        ObservationInput longObs = obs(longA.token, longB.token, multi, multi + 60_000);
        equal(true, service.observe(A, longObs).matched);
        equal(previousPairs + 2, dao.pairs.size());
        equal(40_000L, dao.pairs.stream().skip(previousPairs).mapToLong(p -> p.end - p.start).sum());
        equal(true, service.observe(A, longObs).matched);
        equal(previousPairs + 2, dao.pairs.size());
        equal(2, service.history(A, multi, multi + 60_000).size());
        equal(1L, service.dayHistory(A, multi, multi + 60_000).observations.matched);
        equal(2L, service.dayHistory(B, multi, multi + 60_000).observations.matched);
        equal(0L, service.dayHistory(A, multi + 60_000, multi + 70_000).observations.matched);
        denied(HttpStatus.BAD_REQUEST, () -> service.dayHistory(A, multi, null));
        equal(1, service.history(B, multi + 15_000, multi + 25_000).size());
        denied(HttpStatus.BAD_REQUEST, () -> service.history(A, multi, null));
        denied(HttpStatus.BAD_REQUEST, () -> service.history(A, multi, multi + 100_000_000));
        equal(0, service.history(C, multi, multi + 60_000).size());
        System.out.println("PASS: " + checks + " account proximity authorization / consent / matching checks");
    }
}
