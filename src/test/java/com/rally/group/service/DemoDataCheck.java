package com.rally.group.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.group.controller.ActivityLinkController;
import com.rally.group.dto.ActivityHistory.Companion;
import com.rally.group.dto.ActivityLinks.*;
import com.rally.group.dto.ClubCommunity.Membership;
import com.rally.group.dto.JointActivity;
import com.rally.group.dto.JointActivity.Session;
import com.rally.group.dto.PartnerHome;
import com.rally.group.dto.RecruitmentDto.Type;
import com.rally.group.exception.GroupActionException;
import com.rally.group.proximity.dto.ClubProximity.*;
import com.rally.group.proximity.service.ClubProximityService;
import java.lang.reflect.Proxy;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import javax.sql.DataSource;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.core.env.MapPropertySource;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

/** Reads group-demo-seed.sql through the real services on the isolated database, one account per scenario. */
public final class DemoDataCheck {
    private static JdbcTemplate jdbc;
    private static int checks;

    private static void check(boolean value, String label) {
        if (!value) throw new AssertionError(label);
        checks++;
    }

    private static void rejected(HttpStatus expected, String label, Runnable action) {
        try {
            action.run();
        } catch (GroupActionException error) {
            check(error.status == expected, label + ": " + error.status + " " + error.getMessage());
            return;
        }
        throw new AssertionError(label + " was accepted");
    }

    private static HttpServletRequest as(String login) {
        HttpSession session = (HttpSession) Proxy.newProxyInstance(DemoDataCheck.class.getClassLoader(),
                new Class<?>[] {HttpSession.class}, (proxy, method, args) ->
                        method.getName().equals("getAttribute") && "loginId".equals(args[0]) ? login : null);
        return (HttpServletRequest) Proxy.newProxyInstance(DemoDataCheck.class.getClassLoader(),
                new Class<?>[] {HttpServletRequest.class}, (proxy, method, args) ->
                        method.getName().equals("getSession") && login != null ? session : null);
    }

    private static long id(String sql, Object... values) {
        return jdbc.queryForObject(sql, Long.class, values);
    }

    private static Companion named(List<Companion> companions, String name) {
        return companions.stream().filter(row -> row.name.equals(name)).findFirst().orElseThrow();
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 2 || !args[0].matches("jdbc:mysql://127\\.0\\.0\\.1:[0-9]+/rally\\?.+")) {
            throw new IllegalArgumentException("Isolated JDBC URL and data directory required");
        }
        var source = new DriverManagerDataSource(args[0], "root", "");
        jdbc = new JdbcTemplate(source);
        Path data = Paths.get(jdbc.queryForObject("SELECT @@datadir", String.class)).toRealPath();
        if (!data.equals(Paths.get(args[1]).toRealPath())) throw new IllegalStateException("Not the isolated test database");
        Path media = Files.createDirectories(data.getParent().resolve("media"));
        try (var context = new AnnotationConfigApplicationContext()) {
            context.getEnvironment().getPropertySources().addFirst(new MapPropertySource("check",
                    Map.of("RALLY_MEDIA_DIR", media.toString())));
            context.registerBean(DataSource.class, () -> source);
            context.registerBean(JdbcTemplate.class, () -> jdbc);
            context.scan("com.rally.group", "com.rally.match", "com.rally.analysis");
            context.refresh();
            run(context);
        }
        System.out.println("PASS: " + checks + " demo account scenario, joint activity and permission checks");
    }

    private static void run(AnnotationConfigApplicationContext beans) throws Exception {
        var links = beans.getBean(ActivityLinkController.class);
        var clubs = beans.getBean(ClubCommunityService.class);
        var partners = beans.getBean(PartnerService.class);
        var posts = beans.getBean(RecruitmentService.class);
        var proximity = beans.getBean(ClubProximityService.class);
        long songpa = id("SELECT id FROM group_club WHERE owner = 'user:demo_owner'");
        long bucheon = id("SELECT id FROM group_club WHERE owner = 'user:demo_bucheon'");

        // Accounts and roles.
        check(clubs.status(songpa, "user:demo_owner") == Membership.OWNER, "owner");
        check(clubs.status(songpa, "user:demo_member") == Membership.MEMBER, "member");
        check(clubs.status(songpa, "user:demo_apply") == Membership.PENDING, "applicant");
        check(clubs.status(songpa, "user:demo_noclub") == Membership.NONE, "no club");
        check(id("SELECT COUNT(*) FROM group_club_member WHERE actor = 'user:demo_multi' AND status = 'MEMBER'") == 3, "several clubs");
        rejected(HttpStatus.UNAUTHORIZED, "signed out", () -> links.joint(null, as(null)));

        // The active member: repeated partners, results, events, matches and videos.
        JointActivity active = links.joint(null, as("demo_active"));
        check(active.unavailable.isEmpty(), "every source was read " + active.unavailable);
        String json = new ObjectMapper().writeValueAsString(active) + new ObjectMapper().writeValueAsString(partners.view("user:demo_active"));
        check(!json.contains("demo_"), "login IDs stay private");
        Companion repeat = active.companions.get(0);
        check(repeat.name.equals("태오") && repeat.days == 8 && repeat.level != null, "the most frequent partner first");
        long singles = id("SELECT COUNT(*) FROM match_entry m WHERE m.title LIKE '[TEST]%' AND m.match_type = '단식' AND m.status = 'COMPLETED' "
                + "AND (SELECT COUNT(*) FROM match_participant p WHERE p.match_id = m.id AND p.member_id IN ('demo_active', 'demo_repeat')) = 2");
        check(repeat.wins + repeat.losses == singles && repeat.wins == 4 && repeat.losses == 1, "singles results " + repeat.wins + ":" + repeat.losses);
        check(repeat.matches > singles, "doubles count as shared matches without a winner");
        check(named(links.joint(null, as("demo_repeat")).companions, "유나").losses == 4, "the same results from the other side");
        Session last = active.sessions.stream().filter(session -> session.events.stream().anyMatch(event -> event.title.equals("수요 정기운동")))
                .findFirst().orElseThrow();
        check(active.days == 10 && active.count == 10 && active.sessions.size() == 10, "days and exercises " + active.days + ":" + active.count);
        check(active.totalMs == active.sessions.stream().mapToLong(session -> session.totalMs).sum(), "separate exercises add up");
        check(active.matches == active.sessions.stream().flatMap(session -> session.matches.stream()).map(match -> match.id).distinct().count(),
                "each match once");
        check(last.totalMs == 100 * 60_000L && last.people.size() == 5, "several people nearby count the time once");
        check(last.people.stream().filter(person -> person.first).map(person -> person.name).collect(Collectors.toList()).equals(List.of("다은")), "first joint exercise");
        check(last.matches.stream().filter(match -> match.linked).count() == 2
                && last.matches.stream().filter(match -> !match.linked).map(match -> match.title).collect(Collectors.toList())
                        .equals(List.of("[TEST] 연결 전 단식 경기")), "linked matches and a suggestion");
        check(last.analyses.size() == 1 && last.analyses.get(0).mine, "linked video");
        Session alone = active.sessions.stream().filter(session -> session.events.isEmpty()).findFirst().orElseThrow();
        check(alone.matches.size() == 1 && !alone.matches.get(0).linked, "a match without an event");
        check(active.sessions.stream().flatMap(session -> session.videos.stream()).count() == 1
                && alone.videos.size() == 1 && alone.videos.get(0).videoId != null, "an unlinked video is suggested once");
        Session nothing = links.joint(songpa, as("demo_17")).sessions.stream().filter(session -> session.events.isEmpty()).findFirst().orElseThrow();
        check(nothing.matches.isEmpty() && nothing.analyses.isEmpty() && nothing.videos.isEmpty(), "nothing to link");
        check(links.joint(null, as("demo_13")).sessions.stream().anyMatch(session -> session.totalMs == 100 * 60_000L), "overlapping records are joined");
        check(links.joint(bucheon, as("demo_active")).sessions.stream().allMatch(session -> session.clubId == bucheon), "one club only");
        for (String login : List.of("demo_new", "demo_noclub", "demo_apply")) {
            JointActivity none = links.joint(null, as(login));
            check(none.sessions.isEmpty() && none.companions.isEmpty(), "no joint exercise: " + login);
        }
        check(links.joint(songpa, as("demo_noclub")).sessions.isEmpty(), "another club's records stay private");

        // An event next to the viewer's own records.
        long wednesday = id("SELECT e.id FROM group_club_event e JOIN group_match_link l ON l.event_id = e.id JOIN match_entry m ON m.id = l.match_id "
                + "WHERE m.title = '[TEST] 수요 단식'");
        var nearby = links.eventRecords(wednesday, as("demo_owner"));
        check(nearby.size() == 5 && nearby.stream().allMatch(person -> person.participant), "participants nearby");
        check(links.eventRecords(wednesday, as("demo_19")).isEmpty(), "only the viewer's own records");
        rejected(HttpStatus.FORBIDDEN, "event records of a club for a non-member", () -> links.eventRecords(wednesday, as("demo_noclub")));
        rejected(HttpStatus.FORBIDDEN, "event records for an applicant", () -> links.eventRecords(wednesday, as("demo_apply")));
        check(id("SELECT COUNT(*) FROM group_event_checkin WHERE event_id = ? AND actor = 'user:demo_member'", wednesday) == 0,
                "proximity never marks attendance");

        // Partners.
        PartnerHome home = partners.view("user:demo_active");
        check(home.companions.get(0).name.equals("태오") && home.companions.get(0).recruitmentId != null, "partner with an open post");
        check(home.suggestions.stream().anyMatch(row -> row.reasons.contains("함께 운동한 날 8일")), "reason from joint exercise");
        check(home.matches.stream().allMatch(match -> match.record != null) && home.matches.stream()
                .filter(match -> match.partner.equals("태오")).allMatch(match -> match.record.days == 8 && match.record.matches > 0), "partner records");
        check(partners.view("user:demo_23").matches.stream().anyMatch(match -> match.record.days == 0 && match.record.level != null), "a partner without joint exercise");
        long mine = id("SELECT id FROM group_recruitment WHERE title = '[TEST] 단식 파트너 구해요'");
        String key = home.companions.stream().filter(row -> row.name.equals("한결")).findFirst().orElseThrow().key;
        partners.inviteCompanion("user:demo_active", key, mine);
        partners.inviteCompanion("user:demo_active", key, mine);
        check(id("SELECT COUNT(*) FROM group_inbox WHERE actor = 'user:demo_owner' AND title LIKE '함께 운동한 회원의 파트너 모집%'") == 1, "one invitation");
        rejected(HttpStatus.FORBIDDEN, "someone else's post", () -> partners.inviteCompanion("user:demo_repeat", key, mine));
        rejected(HttpStatus.NOT_FOUND, "no joint exercise", () -> partners.inviteCompanion("user:demo_active", "0", mine));
        check(posts.requirePost(mine).type == Type.PARTNER && posts.requirePost(mine).approved == 0, "an invitation confirms nobody");

        accounts(beans, links, partners, songpa, bucheon, repeat);
        videos(links);
        totals(links, songpa, bucheon);
        times(links, wednesday, bucheon);
    }

    /** Recognition follows the account. A shared club is never needed, and the records still find their club and event. */
    private static void accounts(AnnotationConfigApplicationContext beans, ActivityLinkController links, PartnerService partners,
            long songpa, long bucheon, Companion repeat) throws Exception {
        var proximity = beans.getBean(ClubProximityService.class);
        String active = "user:demo_active", none = "user:demo_noclub", outside = "user:demo_22";
        rejected(HttpStatus.CONFLICT, "never turned on", () -> proximity.start(active));
        for (String actor : List.of(active, "user:demo_repeat", "user:demo_new", outside, none)) proximity.change(actor, new Setting(true));
        proximity.change("user:nobody", new Setting(true));
        check(!proximity.setting("user:nobody").enabled, "only a member of RALLY");
        jdbc.update("UPDATE group_proximity_setting SET updated_at = '2000-01-01' WHERE actor = 'user:demo_new'");
        check(!proximity.setting("user:demo_new").enabled, "an earlier account of the same ID agreed, not this one");
        proximity.change("user:demo_new", new Setting(true));

        Lease a = proximity.start(active), b = proximity.start("user:demo_repeat"), n = proximity.start("user:demo_new"), o = proximity.start(none);
        TokenInput input = new TokenInput();
        input.ownToken = a.token; input.peerToken = b.token;
        Peer peer = proximity.checkPeer(active, input).peer;
        check(peer.key.equals(repeat.key) && peer.name.equals("태오") && peer.days == 8 && peer.totalMs == repeat.totalMs && peer.level != null, "recognised partner");
        input.peerToken = n.token;
        check(proximity.checkPeer(active, input).peer.days == 0, "first meeting");
        input.peerToken = o.token;
        check(proximity.checkPeer(active, input).allowed, "a member without any club");
        jdbc.update("INSERT INTO group_proximity_lease (token, club_id, actor, issued_at_ms, expires_at_ms) VALUES ('0000000000000abc', ?, ?, 1, ?)",
                songpa, "user:demo_repeat", Long.MAX_VALUE);
        input.peerToken = "0000000000000abc";
        check(!proximity.checkPeer(active, input).allowed, "an old token was agreed to for one club only");

        // Both phones report at the same moment. Whichever comes second has to see the first.
        long now = System.currentTimeMillis();
        jdbc.update("UPDATE group_proximity_lease SET issued_at_ms = ? WHERE token IN (?, ?)", now - 3_600_000L, a.token, o.token);
        var pool = java.util.concurrent.Executors.newFixedThreadPool(2);
        try {
            for (int round = 0; round < 25; round++) {
                long start = now - 540_000L + round * 20_000L;
                var both = pool.invokeAll(List.of(
                        () -> proximity.observe(active, seen(a.token, o.token, start)), () -> proximity.observe(none, seen(o.token, a.token, start))));
                for (var one : both) one.get();
            }
        } finally {
            pool.shutdown();
        }
        check(id("SELECT COUNT(*) FROM group_proximity_activity WHERE club_id IS NULL") == 25, "simultaneous reports always match");
        check(proximity.dayHistory(none, now - 3_600_000L, now + 1000).records.size() == 25, "history without a club");
        proximity.change(none, new Setting(false));
        rejected(HttpStatus.CONFLICT, "turned off", () -> proximity.start(none));
        check(!proximity.checkPeer(active, seen(a.token, o.token, now)).allowed, "turned off for everyone at once");
        check(links.joint(null, as("demo_noclub")).companions.size() == 1, "turning off keeps the records");

        // The same record in every connected feature.
        Session today = links.joint(null, as("demo_noclub")).sessions.get(0);
        check(today.clubId == null && today.clubName == null && today.people.size() == 1 && today.events.isEmpty(), "a record of the account");
        String key = partners.view(none).companions.get(0).key;
        check(partners.view(none).companions.size() == 1 && key.equals(proximity.dayHistory(none, now - 3_600_000L, now + 1000).records.get(0).peerKey), "suggested as a partner");
        check(links.joint(songpa, as("demo_active")).companions.stream().noneMatch(person -> person.key.equals(links.joint(null, as("demo_active")).companions.stream()
                .filter(row -> row.days == 1 && row.totalMs == 25 * 15_000L).findFirst().orElseThrow().key)), "not a companion of the club");

        String from = java.time.LocalDateTime.ofInstant(java.time.Instant.ofEpochMilli(now - 40 * 86_400_000L), java.time.ZoneOffset.UTC).toString();
        jdbc.update("INSERT INTO group_club_event (club_id, title, starts_at_utc, ends_at_utc, venue) VALUES (?, 'account event', ?, ? + INTERVAL 2 HOUR, 'v')", songpa, from, from);
        long event = id("SELECT MAX(id) FROM group_club_event");
        jdbc.update("INSERT INTO group_club_attendance (event_id, actor) VALUES (?, ?)", event, "user:demo_19");
        long during = now - 40 * 86_400_000L + 600_000L;
        record(null, "demo_19", "demo_20", during, 30);
        record(null, "demo_19", "demo_noclub", during, 30);
        var there = links.eventRecords(event, as("demo_19"));
        check(there.size() == 1 && there.get(0).totalMs == 30 * 60_000L, "an event shows fellow members, not a passer-by");
        Session joined = links.joint(null, as("demo_19")).sessions.stream().filter(session -> session.clubId == null).findFirst().orElseThrow();
        check(joined.people.size() == 2 && joined.events.size() == 1 && joined.events.get(0).clubId == songpa
                && joined.events.get(0).clubName != null && joined.events.get(0).attending, "the event is found without a club on the record");
        check(links.joint(null, as("demo_noclub")).sessions.stream().allMatch(session -> session.events.isEmpty()), "an event of a club stays private");
        Session club = links.joint(songpa, as("demo_19")).sessions.stream().filter(session -> session.startedAtMs == during).findFirst().orElseThrow();
        check(club.clubId == songpa && club.people.size() == 1 && club.events.size() == 1, "the club shows its own members");
        check(links.joint(bucheon, as("demo_19")).sessions.isEmpty(), "and no other club does");
        // Leave the fixtures of the following checks as they were.
        jdbc.update("DELETE FROM group_proximity_activity WHERE club_id IS NULL");
        jdbc.update("DELETE FROM group_proximity_observation WHERE club_id IS NULL");
        jdbc.update("DELETE FROM group_club_attendance WHERE event_id = ?", event);
        jdbc.update("DELETE FROM group_club_event WHERE id = ?", event);
    }

    private static ObservationInput seen(String own, String peer, long start) {
        ObservationInput input = new ObservationInput();
        input.ownToken = own; input.peerToken = peer; input.startedAtMs = start; input.endedAtMs = start + 15_000L;
        return input;
    }

    private static Session wednesday(ActivityLinkController links) {
        return links.joint(null, as("demo_repeat")).sessions.stream()
                .filter(session -> session.people.stream().anyMatch(person -> person.name.equals("다은"))).findFirst().orElseThrow();
    }

    /** The viewer picks both the match and the player. Nothing is linked or named by itself. */
    private static void videos(ActivityLinkController links) {
        Session day = wednesday(links);
        check(day.videos.size() == 1 && day.videos.get(0).title.equals("[TEST] 연결 전 수요 단식 영상"), "a video of the same evening");
        String video = day.videos.get(0).videoId;
        long match = day.matches.stream().filter(row -> row.title.equals("[TEST] 수요 단식")).findFirst().orElseThrow().id;
        View before = links.view(Target.MATCH, match, as("demo_repeat"));
        check(before.analyses.isEmpty() && before.people.size() == 2 && before.linkedVideos.isEmpty(), "only players can be the subject");
        check(before.people.stream().noneMatch(person -> person.nearby), "nobody nearby is marked as the subject");
        NewAnalysis input = new NewAnalysis();
        input.videoId = video;
        input.subject = before.people.stream().filter(person -> !person.me).findFirst().orElseThrow().key;
        View after = links.addAnalysis(Target.MATCH, match, input, as("demo_repeat"));
        check(after.analyses.size() == 1 && after.analyses.get(0).subject.equals("유나") && !after.analyses.get(0).shared
                && after.linkedVideos.equals(List.of(video)), "the chosen match and player");
        check(wednesday(links).videos.isEmpty() && wednesday(links).analyses.size() == 1, "a linked video is not suggested again");
        rejected(HttpStatus.CONFLICT, "a video is linked once", () -> links.addAnalysis(Target.MATCH, match, input, as("demo_repeat")));
        check(links.joint(null, as("demo_member")).sessions.stream().allMatch(session -> session.videos.isEmpty()), "a failed analysis is not suggested");
    }

    private static void record(Long club, String first, String second, long startMs, long minutes) {
        String[] tokens = {token(club, first), token(club, second)};
        long[] seen = new long[2];
        for (int side = 0; side < 2; side++) {
            jdbc.update("INSERT IGNORE INTO group_proximity_lease (token, club_id, actor, issued_at_ms, expires_at_ms) VALUES (?, ?, ?, 0, 7200000)",
                    tokens[side], club, "user:" + (side == 0 ? first : second));
        }
        for (int side = 0; side < 2; side++) {
            jdbc.update("INSERT INTO group_proximity_observation (club_id, observer_token, peer_token, started_at_ms, ended_at_ms) VALUES (?, ?, ?, ?, ?)",
                    club, tokens[side], tokens[1 - side], startMs, startMs + minutes * 60_000);
            seen[side] = id("SELECT id FROM group_proximity_observation WHERE observer_token = ? AND peer_token = ? AND started_at_ms = ?",
                    tokens[side], tokens[1 - side], startMs);
        }
        jdbc.update("INSERT INTO group_proximity_activity (club_id, observation_a, observation_b, started_at_ms, ended_at_ms) VALUES (?, ?, ?, ?, ?)",
                club, seen[0], seen[1], startMs, startMs + minutes * 60_000);
    }

    private static String token(Long club, String login) {
        return String.format("%016x", (club + ":" + login).hashCode() & 0xffffffffL);
    }

    /** Totals keep counting after the list has reached its limit. */
    private static void totals(ActivityLinkController links, long songpa, long bucheon) {
        long day = 86_400_000L, noon = Math.floorDiv(System.currentTimeMillis(), day) * day + 3 * 3_600_000L;
        for (int ago = 1; ago <= 130; ago++) record(songpa, "demo_19", "demo_20", noon - ago * day, 30);
        record(songpa, "demo_19", "demo_20", noon - day + 3_600_000L, 15);
        jdbc.update("INSERT INTO match_entry (title, match_date, match_type, location_name, status, host_id) VALUES ('old', ?, '단식', 'court', 'COMPLETED', 'demo_19')",
                java.time.LocalDate.ofEpochDay((noon - 125 * day) / day) + " 12:05 ~ 12:20");
        jdbc.update("INSERT INTO match_participant (match_id, member_id, status) SELECT id, 'demo_20', 'JOINED' FROM match_entry WHERE title = 'old'");
        JointActivity many = links.joint(null, as("demo_19"));
        check(many.sessions.size() == 100 && many.days == 130 && many.count == 130, "every day is counted " + many.days + ":" + many.count);
        check(many.totalMs == (130 * 30 + 15) * 60_000L && many.totalMs == many.companions.get(0).totalMs
                && many.companions.get(0).days == 130, "every minute is counted " + many.totalMs);
        check(many.matches == 1 && many.sessions.stream().allMatch(session -> session.matches.isEmpty()), "a match older than the list");

        JointActivity before = links.joint(null, as("demo_multi"));
        Session evening = before.sessions.stream().filter(session -> session.clubId == songpa).findFirst().orElseThrow();
        record(bucheon, "demo_multi", "demo_22", evening.startedAtMs - 6 * 3_600_000L, 30);
        JointActivity after = links.joint(null, as("demo_multi"));
        check(after.days == before.days && after.count == before.count + 1 && after.totalMs == before.totalMs + 30 * 60_000L,
                "two clubs on one day are one day and two exercises");
    }

    /** Only the time inside an event belongs to it, and a match elsewhere does not. */
    private static void times(ActivityLinkController links, long event, long bucheon) {
        java.time.LocalDateTime start = jdbc.queryForObject("SELECT starts_at_utc FROM group_club_event WHERE id = ?", java.time.LocalDateTime.class, event);
        String move = "UPDATE group_club_event SET starts_at_utc = ?, ends_at_utc = ? WHERE id = ?";
        jdbc.update(move, start.plusMinutes(30), start.plusMinutes(75), event);
        var inside = links.eventRecords(event, as("demo_repeat"));
        check(inside.stream().filter(person -> person.name.equals("유나")).allMatch(person -> person.totalMs == 45 * 60_000L), "only the time inside the event");
        check(inside.stream().filter(person -> person.name.equals("다은")).allMatch(person -> person.totalMs == 25 * 60_000L), "a shorter stay inside the event");
        jdbc.update(move, start.plusMinutes(115), start.plusMinutes(180), event);
        check(links.eventRecords(event, as("demo_repeat")).isEmpty() && links.nearby(event, as("demo_owner")).isEmpty(), "before the event is not during it");
        check(wednesday(links).events.isEmpty() && wednesday(links).matches.size() == 2, "matches keep their own time");
        jdbc.update(move, start, start.plusMinutes(120), event);
        check(links.nearby(event, as("demo_owner")).size() == 5, "participants recorded during the event");

        String single = "UPDATE match_entry SET match_date = ? WHERE title = '[TEST] 수요 단식'";
        String written = jdbc.queryForObject("SELECT match_date FROM match_entry WHERE title = '[TEST] 수요 단식'", String.class);
        jdbc.update(single, "2020-01-01 19:00 ~ 20:00");
        check(wednesday(links).matches.size() == 1, "a match moved to another day");
        jdbc.update(single, written);
        jdbc.update("UPDATE group_match_link l JOIN match_entry m ON m.id = l.match_id SET l.event_id = "
                + "(SELECT MIN(id) FROM group_club_event WHERE club_id = ?) WHERE m.title = '[TEST] 수요 단식'", bucheon);
        check(wednesday(links).matches.size() == 1, "a match of another club");
    }
}
