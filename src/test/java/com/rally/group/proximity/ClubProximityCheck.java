package com.rally.group.proximity;

import com.rally.group.dao.ClubCommunityDao;
import com.rally.group.dao.ClubDao;
import com.rally.group.dto.ClubCommunity.Membership;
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
    private static class Clubs extends ClubDao {
        Clubs() { super(null); }
        @Override public boolean lock(long id) { return id == 1 || id == 2; }
        @Override public boolean closed(long id) { return false; }
        @Override public Optional<String> owner(long id) {
            return id == 1 ? Optional.of(A) : id == 2 ? Optional.of(C) : Optional.empty();
        }
    }
    private static class Members extends ClubCommunityDao {
        Membership b = Membership.MEMBER;
        Members() { super(null); }
        @Override public Membership membership(long id, String actor) {
            if (id == 1 && B.equals(actor)) return b;
            if (id == 1 && C.equals(actor)) return Membership.PENDING;
            return Membership.NONE;
        }
    }
    private static class MemoryDao extends ClubProximityDao {
        final Map<String, LeaseRow> leases = new HashMap<>();
        final List<Obs> observations = new ArrayList<>();
        final List<Pair> pairs = new ArrayList<>();
        MemoryDao() { super(null); }
        static class Obs {
            final String own, peer; final long club; final ObservationRow row;
            Obs(long club, String own, String peer, ObservationRow row) {
                this.club = club; this.own = own; this.peer = peer; this.row = row;
            }
        }
        static class Pair {
            final long id, first, second, club, start, end;
            Pair(long id, long club, long first, long second, long start, long end) {
                this.id = id; this.club = club; this.first = first; this.second = second; this.start = start; this.end = end;
            }
        }
        @Override public Optional<LeaseRow> lease(String token) { return Optional.ofNullable(leases.get(token)); }
        @Override public void stopActive(long club, String actor, long now) {
            new ArrayList<>(leases.values()).stream().filter(l -> l.clubId == club && l.actor.equals(actor)
                    && l.active(now)).forEach(l -> stop(l.token, now));
        }
        @Override public void insertLease(LeaseRow row) { leases.put(row.token, row); }
        @Override public void stop(String token, long now) {
            LeaseRow l = leases.get(token);
            if (l.stoppedAtMs == null) leases.put(token, new LeaseRow(token, l.clubId, l.actor,
                    l.issuedAtMs, l.expiresAtMs, Math.min(now, l.expiresAtMs)));
        }
        @Override public Optional<ObservationRow> existingObservation(String own, String peer, long start, long end) {
            return observations.stream().filter(o -> o.own.equals(own) && o.peer.equals(peer)
                    && o.row.startedAtMs == start && o.row.endedAtMs == end).map(o -> o.row).findFirst();
        }
        @Override public boolean overlapsObservation(long club, String own, String peer, long start, long end) {
            return observations.stream().anyMatch(o -> o.club == club && o.own.equals(own) && o.peer.equals(peer)
                    && o.row.startedAtMs < end && o.row.endedAtMs > start);
        }
        @Override public ObservationRow saveObservation(long club, String own, String peer, long start, long end) {
            return existingObservation(own, peer, start, end).orElseGet(() -> {
                ObservationRow row = new ObservationRow(observations.size() + 1, start, end);
                observations.add(new Obs(club, own, peer, row));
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
        @Override public List<ObservationRow> reverseAll(long club, String own, String peer, ObservationRow row) {
            return observations.stream().filter(o -> o.club == club && o.own.equals(peer) && o.peer.equals(own)
                    && overlap(o.row, row) >= 10_000L)
                    .map(o -> o.row).collect(java.util.stream.Collectors.toList());
        }
        private long overlap(ObservationRow a, ObservationRow b) {
            return Math.min(a.endedAtMs, b.endedAtMs) - Math.max(a.startedAtMs, b.startedAtMs);
        }
        @Override public void insertActivity(long club, long first, long second, long start, long end) {
            long a = Math.min(first, second), b = Math.max(first, second);
            if (pairs.stream().noneMatch(p -> p.first == a && p.second == b))
                pairs.add(new Pair(pairs.size() + 1, club, a, b, start, end));
        }
        @Override public List<Activity> history(long club, String actor) {
            List<Activity> rows = new ArrayList<>();
            for (Pair p : pairs) {
                Obs o = observations.get((int)p.first - 1);
                String own = leases.get(o.own).actor, peer = leases.get(o.peer).actor;
                if (club == p.club && (actor.equals(own) || actor.equals(peer))) {
                    String participant = actor.equals(own) ? peer : own;
                    rows.add(new Activity(p.id, participant, participant.substring("user:".length()), p.start, p.end));
                }
            }
            return rows;
        }
        @Override public List<Activity> history(long club, String actor, long from, long to) {
            return history(club, actor).stream().filter(a -> a.startedAtMs < to && a.endedAtMs > from)
                    .collect(java.util.stream.Collectors.toList());
        }
        @Override public ObservationCounts observationCounts(long club, String actor, long from, long to) {
            List<Obs> own = observations.stream().filter(o -> o.club == club && leases.get(o.own).actor.equals(actor)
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
        Members members = new Members();
        MemoryDao dao = new MemoryDao();
        TransactionTemplate transactions = new TransactionTemplate() {
            @Override public <T> T execute(TransactionCallback<T> callback) {
                return callback.doInTransaction(new SimpleTransactionStatus());
            }
        };
        ClubProximityService service = new ClubProximityService(new Clubs(), members, dao, transactions, clock);
        ClubProximityController ctrl = new ClubProximityController(service, new GroupActor());
        denied(HttpStatus.UNAUTHORIZED, () -> ctrl.start(1, request(null)));
        denied(HttpStatus.FORBIDDEN, () -> service.start(1, C));
        denied(HttpStatus.NOT_FOUND, () -> service.start(99, A));
        Lease a = ctrl.start(1, request("a"));
        Lease b = ctrl.start(1, request("b"));
        Lease c = service.start(2, C);
        equal(true, a.token.matches("[0-9a-f]{16}"));
        equal(false, a.token.equals(b.token));
        equal(ClubProximityService.LEASE_MS, a.expiresAtMs - a.issuedAtMs);
        equal(true, service.checkPeer(1, A, pair(a.token, b.token)).allowed);
        equal(B, service.checkPeer(1, A, pair(a.token, b.token)).peer.key);
        equal(null, service.checkPeer(1, A, pair(a.token, c.token)).peer);
        service.requireActive(1, A, a.token);
        denied(HttpStatus.FORBIDDEN, () -> service.requireActive(1, B, a.token));
        equal(false, service.checkPeer(1, A, pair(a.token, c.token)).allowed);
        equal(false, service.checkPeer(1, A, pair(a.token, a.token)).allowed);
        equal(false, service.checkPeer(1, A, pair(a.token, "ffffffffffffffff")).allowed);
        denied(HttpStatus.FORBIDDEN, () -> service.checkPeer(1, B, pair(a.token, b.token)));
        denied(HttpStatus.FORBIDDEN, () -> service.stop(1, B, a.token));

        clock.now = BASE + 45_000;
        ObservationInput first = obs(a.token, b.token, BASE + 1_000, BASE + 39_470);
        ObservationInput second = obs(b.token, a.token, BASE + 2_827, BASE + 41_269);
        denied(HttpStatus.BAD_REQUEST, () -> service.observe(1, A, obs(a.token, b.token, BASE, BASE + 9_999)));
        denied(HttpStatus.FORBIDDEN, () -> service.observe(1, A, obs(a.token, c.token, BASE, BASE + 10_000)));
        denied(HttpStatus.FORBIDDEN, () -> service.observe(1, B, first));
        denied(HttpStatus.CONFLICT, () -> service.observe(1, A, obs(a.token, b.token, BASE - 1, BASE + 20_000)));
        denied(HttpStatus.CONFLICT, () -> service.observe(1, A, obs(a.token, b.token, BASE, BASE + 50_000)));
        ObservationResult one = service.observe(1, A, first);
        equal(false, one.matched);
        equal(0, service.history(1, A).size());
        DayHistory waiting = ctrl.dayHistory(1, BASE, BASE + 60_000, request("a"));
        equal(0L, waiting.observations.matched);
        equal(1L, waiting.observations.unmatched);
        equal(0L, service.dayHistory(1, B, BASE, BASE + 60_000).observations.unmatched);
        denied(HttpStatus.UNAUTHORIZED, () -> ctrl.dayHistory(1, BASE, BASE + 60_000, request(null)));
        denied(HttpStatus.FORBIDDEN, () -> service.dayHistory(1, C, BASE, BASE + 60_000));
        equal(one.id, service.observe(1, A, first).id);
        equal(1, dao.observations.size());
        ObservationResult two = service.observe(1, B, second);
        equal(true, two.matched);
        equal(true, service.observe(1, A, first).matched);
        equal(two.id, service.observe(1, B, second).id);
        equal(2, dao.observations.size());
        equal(1, dao.pairs.size());
        Activity activity = service.history(1, A).get(0);
        equal("b", activity.peerName);
        equal(B, activity.peerKey);
        equal(36_643L, activity.getDurationMs());
        DayHistory confirmed = service.dayHistory(1, A, BASE, BASE + 60_000);
        equal(1L, confirmed.observations.matched);
        equal(0L, confirmed.observations.unmatched);
        equal(1, confirmed.records.size());
        equal("a", service.history(1, B).get(0).peerName);
        equal(0, service.history(2, C).size());
        denied(HttpStatus.FORBIDDEN, () -> service.history(1, C));

        // 중지 후에도 과거 유효 구간은 제출 가능하나 중지 이후 관측은 거절한다.
        service.stop(1, A, a.token);
        denied(HttpStatus.CONFLICT, () -> service.requireActive(1, A, a.token));
        equal(false, service.checkPeer(1, B, pair(b.token, a.token)).allowed);
        denied(HttpStatus.CONFLICT, () -> service.checkPeer(1, A, pair(a.token, b.token)));
        clock.now += 20_000;
        denied(HttpStatus.CONFLICT, () -> service.observe(1, B,
                obs(b.token, a.token, BASE + 44_000, BASE + 55_000)));
        denied(HttpStatus.CONFLICT, () -> service.observe(1, B,
                obs(b.token, a.token, BASE + 20_000, BASE + 41_000)));
        equal(1, dao.pairs.size()); // 기존 A 관측의 재매칭 방지
        equal(one.id, service.observe(1, A, first).id);

        Lease fresh = service.start(1, A);
        Lease replacement = service.start(1, A);
        equal(false, dao.lease(fresh.token).orElseThrow().active(clock.now));
        equal(true, dao.lease(replacement.token).orElseThrow().active(clock.now));
        members.b = Membership.CANCELLED;
        equal(false, service.checkPeer(1, A, pair(replacement.token, b.token)).allowed);
        denied(HttpStatus.FORBIDDEN, () -> service.history(1, B));
        denied(HttpStatus.FORBIDDEN, () -> service.dayHistory(1, B, BASE, BASE + 60_000));
        service.stop(1, B, b.token); // 탈퇴한 회원도 자신의 참여 중지는 가능
        clock.now = replacement.expiresAtMs;
        denied(HttpStatus.CONFLICT, () -> service.checkPeer(1, A, pair(replacement.token, b.token)));

        members.b = Membership.MEMBER;
        Lease edgeA = service.start(1, A);
        Lease edgeB = service.start(1, B);
        long edge = clock.now;
        clock.now += 60_000;
        service.observe(1, A, obs(edgeA.token, edgeB.token, edge, edge + 12_000));
        equal(false, service.observe(1, B,
                obs(edgeB.token, edgeA.token, edge + 3_001, edge + 15_001)).matched);
        equal(1, dao.pairs.size());
        service.observe(1, A, obs(edgeA.token, edgeB.token, edge + 20_000, edge + 32_000));
        equal(true, service.observe(1, B,
                obs(edgeB.token, edgeA.token, edge + 22_000, edge + 34_000)).matched);
        equal(2, dao.pairs.size());
        equal(10_000L, dao.pairs.get(1).end - dao.pairs.get(1).start);
        denied(HttpStatus.CONFLICT, () -> service.observe(1, A,
                obs(edgeA.token, edgeB.token, edge + 20_001, edge + 32_001)));
        equal(false, service.observe(1, A,
                obs(edgeA.token, edgeB.token, edge + 32_000, edge + 42_000)).matched);
        clock.now = edge + 700_000;
        denied(HttpStatus.CONFLICT, () -> service.observe(1, A,
                obs(edgeA.token, edgeB.token, edge + 50_000, edge + 60_000)));
        equal(true, service.observe(1, A,
                obs(edgeA.token, edgeB.token, edge + 20_000, edge + 32_000)).matched);

        // A long observation may overlap two disjoint reverse observations.
        Lease longA = service.start(1, A), longB = service.start(1, B);
        long multi = clock.now;
        clock.now += 90_000;
        service.observe(1, B, obs(longB.token, longA.token, multi, multi + 20_000));
        service.observe(1, B, obs(longB.token, longA.token, multi + 30_000, multi + 50_000));
        int previousPairs = dao.pairs.size();
        ObservationInput longObs = obs(longA.token, longB.token, multi, multi + 60_000);
        equal(true, service.observe(1, A, longObs).matched);
        equal(previousPairs + 2, dao.pairs.size());
        equal(40_000L, dao.pairs.stream().skip(previousPairs).mapToLong(p -> p.end - p.start).sum());
        equal(true, service.observe(1, A, longObs).matched);
        equal(previousPairs + 2, dao.pairs.size());
        equal(2, service.history(1, A, multi, multi + 60_000).size());
        equal(1L, service.dayHistory(1, A, multi, multi + 60_000).observations.matched);
        equal(2L, service.dayHistory(1, B, multi, multi + 60_000).observations.matched);
        equal(0L, service.dayHistory(1, A, multi + 60_000, multi + 70_000).observations.matched);
        denied(HttpStatus.BAD_REQUEST, () -> service.dayHistory(1, A, multi, null));
        equal(1, service.history(1, B, multi + 15_000, multi + 25_000).size());
        denied(HttpStatus.BAD_REQUEST, () -> service.history(1, A, multi, null));
        denied(HttpStatus.BAD_REQUEST, () -> service.history(1, A, multi, multi + 100_000_000));
        denied(HttpStatus.FORBIDDEN, () -> service.history(1, C, multi, multi + 60_000));
        System.out.println("PASS: " + checks + " club proximity authorization / consent / matching checks");
    }
}
