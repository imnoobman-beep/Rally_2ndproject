package com.rally.group.service;

import com.rally.analysis.controller.AnalysisResultController;
import com.rally.group.controller.ActivityLinkController;
import com.rally.group.dto.ActivityLinks.*;
import com.rally.group.dto.ClubCommunity;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.Lifecycle;
import com.rally.group.dto.VenueInfo;
import com.rally.group.exception.GroupActionException;
import com.rally.match.controller.MatchController;
import com.rally.match.dto.MatchDto;
import java.lang.reflect.Proxy;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;
import javax.sql.DataSource;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.core.env.MapPropertySource;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.web.server.ResponseStatusException;

/** Real wiring and SQL for club matches, analyses, reviews and history. Runs only against the isolated MySQL. */
public final class ActivityLinkCheck {
    private static final DateTimeFormatter DAY_TIME = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm").withZone(ZoneId.of("Asia/Seoul"));
    private static int checks;
    private static JdbcTemplate jdbc;

    private static void check(boolean result, String label) {
        if (!result) throw new AssertionError(label);
        checks++;
    }

    private static void rejected(HttpStatus status, String label, Runnable action) {
        HttpStatus actual = null;
        try {
            action.run();
        } catch (GroupActionException error) {
            actual = error.status;
        } catch (ResponseStatusException error) {
            actual = error.getStatus();
        }
        check(actual == status, label + ": " + actual);
    }

    private static HttpServletRequest as(String login) {
        HttpSession session = (HttpSession) Proxy.newProxyInstance(ActivityLinkCheck.class.getClassLoader(),
                new Class<?>[] {HttpSession.class}, (proxy, method, args) ->
                        method.getName().equals("getAttribute") && "loginId".equals(args[0]) ? login : null);
        return (HttpServletRequest) Proxy.newProxyInstance(ActivityLinkCheck.class.getClassLoader(),
                new Class<?>[] {HttpServletRequest.class}, (proxy, method, args) ->
                        method.getName().equals("getSession") && login != null ? session : null);
    }

    private static VenueInfo place(String id, String name, String address, double lat, double lng) {
        VenueInfo place = new VenueInfo();
        place.placeId = id;
        place.name = name;
        place.address = address;
        place.venueType = "체육관";
        place.latitude = lat;
        place.longitude = lng;
        return place;
    }

    private static NewMatch game(String title, Instant start, String... players) {
        NewMatch game = new NewMatch();
        game.title = title;
        game.matchDate = DAY_TIME.format(start) + " ~ " + DAY_TIME.format(start.plus(1, ChronoUnit.MINUTES)).substring(11);
        game.matchType = players.length > 1 ? "복식" : "단식";
        game.locationName = "링크 체육관";
        game.locationAddress = "서울 링크로 1";
        game.players = List.of(players);
        return game;
    }

    private static String key(View view, String name) {
        return view.people.stream().filter(person -> person.name.equals(name)).findFirst().orElseThrow().key;
    }

    private static boolean listed(MatchController matches, long id, String login) {
        return matches.listMatches(as(login)).stream().anyMatch(match -> match.getId() == id);
    }

    private static long publicMatch(MatchController matches, String host, Instant start) {
        MatchDto dto = new MatchDto();
        dto.setTitle("public game");
        dto.setMatchDate(DAY_TIME.format(start) + " ~ 23:59");
        dto.setEndTime("23:59");
        dto.setMatchType("단식");
        dto.setLocationName("링크 체육관");
        dto.setLocationAddress("서울 링크로 1");
        dto.setHostId(host);
        return ((Number) matches.createMatch(dto, as(host)).get("id")).longValue();
    }

    private static int count(String sql, Object... values) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + sql, Integer.class, values);
    }

    /** Korean noon, so that a match a few minutes later never crosses midnight. */
    private static Instant noon(int days) {
        return java.time.LocalDate.now(ZoneId.of("Asia/Seoul")).plusDays(days).atTime(12, 0).atZone(ZoneId.of("Asia/Seoul")).toInstant();
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 2 || !args[0].matches("jdbc:mysql://127\\.0\\.0\\.1:[0-9]+/rally\\?.+")) {
            throw new IllegalArgumentException("Isolated JDBC URL and data directory required");
        }
        var source = new DriverManagerDataSource(args[0], "root", "");
        jdbc = new JdbcTemplate(source);
        Path data = java.nio.file.Paths.get(jdbc.queryForObject("SELECT @@datadir", String.class)).toRealPath();
        if (!data.equals(java.nio.file.Paths.get(args[1]).toRealPath())
                || !data.getParent().getFileName().toString().startsWith("rally-phase3-mysql-")) {
            throw new IllegalStateException("Not the isolated test database");
        }
        Path media = Files.createDirectories(data.getParent().resolve("media"));
        try (var context = new AnnotationConfigApplicationContext()) {
            context.getEnvironment().getPropertySources().addFirst(new MapPropertySource("check",
                    Map.of("RALLY_MEDIA_DIR", media.toString())));
            context.registerBean(DataSource.class, () -> source);
            context.registerBean(JdbcTemplate.class, () -> jdbc);
            context.scan("com.rally.group", "com.rally.match", "com.rally.analysis");
            context.refresh();
            run(context, media);
        }
        System.out.println("PASS: " + checks + " activity link, sharing, venue, history and privacy checks");
    }

    private static void run(AnnotationConfigApplicationContext beans, Path media) throws Exception {
        var clubs = beans.getBean(ClubCommunityService.class);
        var posts = beans.getBean(RecruitmentService.class);
        var applying = beans.getBean(RecruitmentApplicationService.class);
        var links = beans.getBean(ActivityLinkController.class);
        var matches = beans.getBean(MatchController.class);
        var partners = beans.getBean(PartnerService.class);
        for (String id : List.of("host", "staff", "mate", "third", "guest", "stranger")) {
            jdbc.update("INSERT INTO member(id,pw,nickname,name) VALUES (?,'x',?,?)", "link_" + id, id, id);
        }
        String owner = "user:link_host", staff = "user:link_staff", mate = "user:link_mate", third = "user:link_third", guest = "user:link_guest";
        VenueInfo gym = place("777", "링크 체육관", "서울 링크로 1", 37.5, 127.0);
        var profile = new com.rally.group.dto.ClubDto.Input();
        profile.name = "링크 클럽"; profile.region = "서울"; profile.venue = gym.name; profile.venueInfo = gym; profile.schedule = "토요일";
        long club = clubs.save(null, owner, profile).id;
        for (String actor : List.of(staff, mate, third)) {
            jdbc.update("INSERT INTO group_club_member (club_id, actor, status, staff) VALUES (?, ?, 'MEMBER', ?)", club, actor, actor.equals(staff));
        }
        Instant start = noon(3);
        var input = new ClubCommunity.EventInput();
        input.title = "링크 모임"; input.venue = gym.name; input.venueInfo = gym;
        input.startsAt = start.toString(); input.endsAt = start.plus(3, ChronoUnit.HOURS).toString();
        long event = clubs.addEvent(club, owner, input).events.get(0).id;

        // Who may look, and who may register.
        rejected(HttpStatus.UNAUTHORIZED, "signed out", () -> links.view(Target.EVENT, event, as(null)));
        rejected(HttpStatus.FORBIDDEN, "non-member", () -> links.view(Target.EVENT, event, as("link_stranger")));
        rejected(HttpStatus.NOT_FOUND, "missing event", () -> links.view(Target.EVENT, 999999, as("link_host")));
        clubs.attend(club, event, owner, true);
        check(!links.view(Target.EVENT, event, as("link_host")).canAddMatch, "one participant is not enough");
        clubs.attend(club, event, mate, true);
        clubs.attend(club, event, third, true);
        View view = links.view(Target.EVENT, event, as("link_host"));
        check(view.canAddMatch && view.people.size() == 3 && view.people.stream().filter(person -> person.me).count() == 1, "candidates");
        String json = new com.fasterxml.jackson.databind.ObjectMapper().writeValueAsString(view);
        check(!json.contains("link_mate"), "login IDs stay private");
        View idle = links.view(Target.EVENT, event, as("link_staff"));
        check(!idle.participant && !idle.canAddMatch && idle.people.isEmpty(), "member without attendance only looks");
        String mateKey = key(view, "mate"), thirdKey = key(view, "third");
        rejected(HttpStatus.CONFLICT, "outsider registers", () -> links.addMatch(Target.EVENT, event, game("x", start, mateKey), as("link_staff")));
        rejected(HttpStatus.BAD_REQUEST, "other day", () -> links.addMatch(Target.EVENT, event, game("x", noon(5), mateKey), as("link_host")));
        rejected(HttpStatus.BAD_REQUEST, "nobody chosen", () -> links.addMatch(Target.EVENT, event, game("x", start), as("link_host")));
        rejected(HttpStatus.CONFLICT, "unknown player", () -> links.addMatch(Target.EVENT, event, game("x", start, "nope"), as("link_host")));
        NewMatch wrong = game("x", start, mateKey, thirdKey);
        wrong.matchType = "단식";
        rejected(HttpStatus.BAD_REQUEST, "three in singles", () -> links.addMatch(Target.EVENT, event, wrong, as("link_host")));

        // Several matches in one event, hidden from everyone who does not play.
        long singles = links.addMatch(Target.EVENT, event, game("singles", start, mateKey), as("link_host")).matches.get(0).match.getId();
        View both = links.addMatch(Target.EVENT, event, game("doubles", start.plus(1, ChronoUnit.HOURS), mateKey, thirdKey), as("link_host"));
        check(both.matches.size() == 2 && both.matches.get(0).host && both.matches.get(1).players.size() == 3, "several matches per event");
        long doubles = both.matches.get(1).match.getId();
        check(count("group_inbox WHERE actor = ? AND title LIKE '경기 참가자로%'", mate) == 2, "players are told");
        check(listed(matches, singles, "link_host") && listed(matches, singles, "link_mate"), "players keep their match list");
        check(!listed(matches, singles, "link_third"), "hidden from another member");
        check(!listed(matches, singles, null) && !listed(matches, singles, "link_stranger"), "hidden from visitors and strangers");
        View member = links.view(Target.EVENT, event, as("link_staff"));
        check(member.matches.size() == 2 && !member.matches.get(0).player && member.matches.get(0).match.getHostId().isEmpty(), "club member sees results without the host ID");
        rejected(HttpStatus.FORBIDDEN, "public join", () -> matches.joinMatch(singles, null, as("link_stranger")));
        rejected(HttpStatus.FORBIDDEN, "stranger deletes", () -> matches.deleteMatch(singles, as("link_stranger")));
        rejected(HttpStatus.UNAUTHORIZED, "signed-out delete", () -> matches.deleteMatch(singles, as(null)));
        rejected(HttpStatus.FORBIDDEN, "cancel for someone else", () -> matches.cancelJoin(singles, "link_mate", as("link_host")));
        rejected(HttpStatus.CONFLICT, "created match cannot become public", () -> links.unlinkMatch(singles, as("link_host")));

        // Linking a match that was public before, and undoing it.
        long open = publicMatch(matches, "link_host", start);
        check(links.linkable(Target.EVENT, event, as("link_host")).isEmpty(), "a match without an opponent cannot be linked");
        long outside = publicMatch(matches, "link_host", start);
        matches.joinMatch(outside, null, as("link_stranger"));
        rejected(HttpStatus.CONFLICT, "match with an outsider", () -> links.linkMatch(Target.EVENT, event, outside, as("link_host")));
        matches.joinMatch(open, "link_mate", as("link_mate"));
        long foreign = publicMatch(matches, "link_mate", start);
        long otherDay = publicMatch(matches, "link_host", noon(9));
        check(links.linkable(Target.EVENT, event, as("link_host")).stream().map(MatchDto::getId).collect(java.util.stream.Collectors.toList())
                .equals(List.of(open)), "only my match of that day can be linked");
        rejected(HttpStatus.CONFLICT, "someone else's match", () -> links.linkMatch(Target.EVENT, event, foreign, as("link_host")));
        rejected(HttpStatus.CONFLICT, "match of another day", () -> links.linkMatch(Target.EVENT, event, otherDay, as("link_host")));
        check(listed(matches, open, null), "public before linking");
        links.linkMatch(Target.EVENT, event, open, as("link_host"));
        check(!listed(matches, open, null), "private once linked");
        rejected(HttpStatus.CONFLICT, "linked twice", () -> links.linkMatch(Target.EVENT, event, open, as("link_host")));
        rejected(HttpStatus.FORBIDDEN, "unlink by another member", () -> links.unlinkMatch(open, as("link_mate")));
        links.unlinkMatch(open, as("link_host"));
        check(listed(matches, open, null), "public again");
        // The home calendar, my page and the club read the same event.
        check(myEvent(clubs, owner, event).attending && myEvent(clubs, mate, event).attending, "my events of the owner and a member");
        check(clubs.myEvents("user:link_stranger").isEmpty(), "no events for outsiders");
        ordinary(matches, open, start);

        // Moving the event, leaving it and cancelling it.
        input.startsAt = noon(4).toString(); input.endsAt = noon(4).plus(3, ChronoUnit.HOURS).toString();
        clubs.editEvent(club, event, owner, input);
        check(links.view(Target.EVENT, event, as("link_host")).matches.stream().allMatch(row -> row.otherDay), "moved event is pointed out");
        check(Instant.parse(myEvent(clubs, mate, event).startsAt).equals(noon(4)), "my events follow a change");
        clubs.attend(club, event, third, false);
        check(clubs.myEvents(third).stream().noneMatch(row -> row.event.id == event), "my events follow a withdrawal");
        check(count("match_participant WHERE match_id = ?", doubles) == 2, "absent member leaves the match");
        links.leaveMatch(doubles, as("link_mate"));
        rejected(HttpStatus.NOT_FOUND, "left already", () -> links.leaveMatch(doubles, as("link_mate")));
        rejected(HttpStatus.CONFLICT, "host cannot leave", () -> links.leaveMatch(doubles, as("link_host")));
        long borrowed = publicMatch(matches, "link_host", noon(4));
        matches.joinMatch(borrowed, null, as("link_mate"));
        links.linkMatch(Target.EVENT, event, borrowed, as("link_host"));
        clubs.attend(club, event, mate, false);
        check(count("group_match_link WHERE match_id = ?", borrowed) == 0 && count("match_participant WHERE match_id = ?", borrowed) == 2,
                "a public match leaves the event with the people who joined it");
        clubs.attend(club, event, mate, true);
        links.linkMatch(Target.EVENT, event, borrowed, as("link_host"));
        long scored = links.addMatch(Target.EVENT, event, game("scored", noon(4), key(links.view(Target.EVENT, event, as("link_host")), "mate")), as("link_host"))
                .matches.stream().filter(row -> row.match.getTitle().equals("scored")).findFirst().orElseThrow().match.getId();
        matches.saveScore(scored, score(0), as("link_mate"));
        rejected(HttpStatus.CONFLICT, "leave after a score", () -> links.leaveMatch(scored, as("link_mate")));
        rejected(HttpStatus.CONFLICT, "cancel after a score", () -> matches.cancelJoin(scored, null, as("link_mate")));
        rejected(HttpStatus.CONFLICT, "delete after a score", () -> matches.deleteMatch(scored, as("link_host")));
        clubs.cancelEvent(club, event, staff);
        check(myEvent(clubs, mate, event).cancelled, "my events follow a cancellation");
        check(count("match_entry WHERE id IN (?, ?)", singles, doubles) == 0 && count("group_match_link WHERE event_id = ?", event) == 1,
                "cancelled event removes its unplayed matches");
        check(count("match_entry WHERE id IN (?, ?, ?, ?)", open, otherDay, outside, borrowed) == 4, "the host's own matches stay");
        check(count("match_participant WHERE match_id = ?", scored) == 2, "a scored match outlives the cancelled event");
        check(!links.view(Target.EVENT, event, as("link_host")).canAddMatch, "cancelled event takes no matches");

        // The host leaving before the game cancels what they registered.
        input.title = "두번째"; input.startsAt = start.toString(); input.endsAt = start.plus(3, ChronoUnit.HOURS).toString();
        long second = clubs.addEvent(club, owner, input).events.stream().filter(row -> row.title.equals("두번째")).findFirst().orElseThrow().id;
        for (String actor : List.of(mate, third)) clubs.attend(club, second, actor, true);
        long mates = links.addMatch(Target.EVENT, second, game("mates", start, key(links.view(Target.EVENT, second, as("link_mate")), "third")), as("link_mate"))
                .matches.get(0).match.getId();
        clubs.attend(club, second, mate, false);
        check(count("match_entry WHERE id = ?", mates) == 0
                && count("group_inbox WHERE actor = ? AND title LIKE '등록자의 참가 취소%'", third) == 1, "host cancels attendance");

        past(beans, club, gym, media);
        recruitments(posts, applying, links, matches, partners, start, gym);

        // Match and analysis deletion clean up their links; closing the club cancels what is ahead.
        clubs.attend(club, second, owner, true);
        long last = links.addMatch(Target.EVENT, second, game("last", start, key(links.view(Target.EVENT, second, as("link_host")), "third")), as("link_host"))
                .matches.get(0).match.getId();
        matches.deleteMatch(last, as("link_host"));
        check(count("group_match_link WHERE match_id = ?", last) == 0, "deleted match drops its link");
        links.addMatch(Target.EVENT, second, game("closing", start, key(links.view(Target.EVENT, second, as("link_host")), "third")), as("link_host"));
        clubs.close(club, owner);
        check(count("group_match_link WHERE event_id = ?", second) == 0, "closing the club");
        rejected(HttpStatus.CONFLICT, "closed club", () -> links.addMatch(Target.EVENT, second, game("x", start, "x"), as("link_host")));

        // Without migration 008 the match tab still works.
        jdbc.execute("RENAME TABLE group_match_link TO group_match_link_away");
        check(listed(matches, open, null), "match list before migration 008");
        matches.joinMatch(foreign, null, as("link_stranger"));
        check(!matches.getVenueReviews("전체", "").isEmpty(), "review list before migration 008");
        jdbc.execute("RENAME TABLE group_match_link_away TO group_match_link");
    }

    /** An event that has ended: results, check-in, analysis sharing, reviews and history. */
    private static void past(AnnotationConfigApplicationContext beans, long club, VenueInfo gym, Path media) throws Exception {
        var links = beans.getBean(ActivityLinkController.class);
        var matches = beans.getBean(MatchController.class);
        var clubs = beans.getBean(ClubCommunityService.class);
        jdbc.update("INSERT INTO group_club_event (club_id, title, starts_at_utc, ends_at_utc, venue, venue_info) "
                + "VALUES (?, 'past', UTC_TIMESTAMP(3) - INTERVAL 48 HOUR, UTC_TIMESTAMP(3) - INTERVAL 47 HOUR, ?, ?)", club, gym.name,
                new com.fasterxml.jackson.databind.ObjectMapper().writeValueAsString(gym));
        long event = jdbc.queryForObject("SELECT MAX(id) FROM group_club_event", Long.class);
        for (String actor : List.of("user:link_host", "user:link_mate", "user:link_third")) {
            jdbc.update("INSERT INTO group_club_attendance (event_id, actor) VALUES (?, ?)", event, actor);
        }
        long now = System.currentTimeMillis(), met = now - 48 * 3_600_000L + 600_000;
        for (String person : List.of("host", "mate")) {
            jdbc.update("INSERT INTO group_proximity_lease (token, club_id, actor, issued_at_ms, expires_at_ms) VALUES (?, ?, ?, ?, ?)",
                    (person.equals("host") ? "y" : "z").repeat(16), club, "user:link_" + person, met - 60_000, met + 3_600_000);
        }
        jdbc.update("INSERT INTO group_proximity_observation (club_id, observer_token, peer_token, started_at_ms, ended_at_ms) VALUES (?, ?, ?, ?, ?), (?, ?, ?, ?, ?)",
                club, "y".repeat(16), "z".repeat(16), met, met + 60_000, club, "z".repeat(16), "y".repeat(16), met, met + 60_000);
        long observation = jdbc.queryForObject("SELECT MAX(id) FROM group_proximity_observation", Long.class);
        jdbc.update("INSERT INTO group_proximity_activity (club_id, observation_a, observation_b, started_at_ms, ended_at_ms) VALUES (?, ?, ?, ?, ?)",
                club, observation - 1, observation, met, met + 60_000);

        View view = links.view(Target.EVENT, event, as("link_host"));
        check(view.people.stream().filter(person -> person.nearby).map(person -> person.name).collect(java.util.stream.Collectors.toList())
                .equals(List.of("mate")), "Bluetooth only suggests");
        check(links.nearby(event, as("link_host")).size() == 1, "manager's own nearby participants");
        rejected(HttpStatus.FORBIDDEN, "member asks for nearby participants", () -> links.nearby(event, as("link_mate")));
        check(count("group_event_checkin WHERE event_id = ?", event) == 0 && view.matches.isEmpty(), "Bluetooth records nothing by itself");

        Instant played = Instant.now().minus(48, ChronoUnit.HOURS);
        NewMatch game = game("played", played, key(view, "mate"));
        String day = DAY_TIME.format(played).substring(0, 10);
        game.matchDate = day + " 00:00 ~ 00:30";
        long match = links.addMatch(Target.EVENT, event, game, as("link_host")).matches.get(0).match.getId();
        var score = score(0);
        score.setFinish(true);
        rejected(HttpStatus.FORBIDDEN, "outsider scores", () -> matches.saveScore(match, score, as("link_third")));
        matches.saveScore(match, score, as("link_mate"));
        var result = links.view(Target.EVENT, event, as("link_staff")).matches.get(0).match;
        check(result.getMyScore() == 21 && result.getStatus().equals("COMPLETED"), "event shows the result");

        rejected(HttpStatus.CONFLICT, "leave a finished match", () -> links.leaveMatch(match, as("link_mate")));
        rejected(HttpStatus.CONFLICT, "delete a finished match", () -> matches.deleteMatch(match, as("link_host")));
        // Registered by mistake and never recorded, so it can still be put right.
        NewMatch mistake = game("mistake", played, key(view, "mate"));
        mistake.matchDate = day + " 00:00 ~ 00:10";
        long unplayed = links.addMatch(Target.EVENT, event, mistake, as("link_host")).matches.stream()
                .filter(row -> row.match.getTitle().equals("mistake")).findFirst().orElseThrow().match.getId();
        links.leaveMatch(unplayed, as("link_mate"));
        matches.deleteMatch(unplayed, as("link_host"));
        check(count("match_entry WHERE id = ?", unplayed) == 0, "unrecorded match can be removed");

        String video = UUID.randomUUID().toString();
        jdbc.update("INSERT INTO analysis_job (member_id, title, video_path, status) VALUES ('link_host', 'smash', ?, 'COMPLETED')", "C:\\rally\\upload\\" + video + ".mp4");
        Path folder = Files.createDirectories(media.resolve("result").resolve(video));
        Files.writeString(folder.resolve("statistics.json"), "{\"players\":{\"1\":{}}}");
        var analysis = new NewAnalysis();
        analysis.videoId = video;
        rejected(HttpStatus.NOT_FOUND, "someone else's video", () -> links.addAnalysis(Target.MATCH, match, analysis, as("link_mate")));
        rejected(HttpStatus.FORBIDDEN, "analysis of a match I did not play", () -> links.view(Target.MATCH, match, as("link_third")));
        analysis.subject = key(links.view(Target.MATCH, match, as("link_host")), "mate");
        var linked = links.addAnalysis(Target.MATCH, match, analysis, as("link_host")).analyses.get(0);
        check(linked.mine && !linked.shared && linked.canOpen && video.equals(linked.videoId), "linked privately");
        rejected(HttpStatus.CONFLICT, "one activity per video", () -> links.addAnalysis(Target.EVENT, event, own(video), as("link_host")));
        var subject = links.view(Target.MATCH, match, as("link_mate")).analyses.get(0);
        check(subject.aboutMe && !subject.canOpen && subject.videoId == null, "the analysed player knows about it");
        rejected(HttpStatus.NOT_FOUND, "not shared yet", () -> links.result(linked.id, as("link_mate")));
        rejected(HttpStatus.FORBIDDEN, "subject cannot share", () -> links.share(linked.id, choice(true), as("link_mate")));
        links.share(linked.id, choice(true), as("link_host"));
        check(count("group_inbox WHERE actor = 'user:link_mate' AND title LIKE '내 영상 분석 공유 동의%'") == 1, "consent is requested");
        jdbc.update("INSERT INTO match_participant (match_id, member_id) VALUES (?, 'link_third')", match);
        check(links.view(Target.MATCH, match, as("link_third")).analyses.isEmpty(), "waits for the player's consent");
        rejected(HttpStatus.NOT_FOUND, "third player before consent", () -> links.result(linked.id, as("link_third")));
        check(links.result(linked.id, as("link_mate")).getBody().has("statistics"), "player may review it first");
        rejected(HttpStatus.FORBIDDEN, "uploader cannot consent for the player", () -> links.agree(linked.id, choice(true), as("link_host")));
        links.agree(linked.id, choice(true), as("link_mate"));
        check(links.result(linked.id, as("link_third")).getBody().has("statistics"), "shared after both agree");
        rejected(HttpStatus.NOT_FOUND, "stranger", () -> links.result(linked.id, as("link_stranger")));
        links.agree(linked.id, choice(false), as("link_mate"));
        rejected(HttpStatus.NOT_FOUND, "consent withdrawn", () -> links.result(linked.id, as("link_third")));
        check(beans.getBean(AnalysisResultController.class).result(UUID.fromString(video), "link_host").getBody().has("statistics"), "original result endpoint");
        rejected(HttpStatus.NOT_FOUND, "original endpoint stays private", () -> {
            try { beans.getBean(AnalysisResultController.class).result(UUID.fromString(video), "link_mate"); }
            catch (java.io.IOException error) { throw new IllegalStateException(error); }
        });

        var review = new NewReview();
        review.rating = 4; review.content = "바닥이 좋아요";
        rejected(HttpStatus.CONFLICT, "not checked in", () -> links.addReview(event, review, as("link_mate")));
        rejected(HttpStatus.CONFLICT, "not a participant", () -> links.addReview(event, review, as("link_staff")));
        String mateKey = clubs.checkIns(club, event, "user:link_host").stream().filter(row -> row.name.equals("mate")).findFirst().orElseThrow().key;
        check(links.nearby(event, as("link_host")).equals(List.of(mateKey)), "nearby key matches the check-in list");
        clubs.checkIn(club, event, "user:link_staff", mateKey, ClubCommunity.CheckInStatus.PRESENT);
        check(links.addReview(event, review, as("link_mate")).review.mine.rating == 4, "checked-in participant reviews");
        rejected(HttpStatus.CONFLICT, "one review per event", () -> links.addReview(event, review, as("link_mate")));
        check(matches.listMatches(as("link_mate")).stream().noneMatch(row -> row.getId() == match && row.isCanReview()),
                "no second review is offered after the event review");
        var matchReview = new com.rally.match.dto.VenueReviewDto();
        matchReview.setRating(5); matchReview.setContent("경기 리뷰");
        check(Boolean.FALSE.equals(matches.submitReview(match, matchReview, as("link_mate")).get("ok")), "event review first, match review refused");
        check(Boolean.TRUE.equals(matches.submitReview(match, matchReview, as("link_host")).get("ok")), "match review still works");
        jdbc.update("INSERT INTO group_event_checkin (event_id, actor, attendance) VALUES (?, 'user:link_host', 'PRESENT')", event);
        rejected(HttpStatus.CONFLICT, "already reviewed through the match", () -> links.addReview(event, review, as("link_host")));

        // Written before the match was linked, or at the same moment: listed once.
        jdbc.update("INSERT INTO venue_review (match_id, member_id, location_name, location_address, rating, content) "
                + "VALUES (?, 'link_mate', '링크 체육관', '서울 링크로 1', 1, 'repeated')", match);
        var listed = matches.getVenueReviews("체육관", "링크로 1").stream().map(row -> row.getContent()).collect(java.util.stream.Collectors.toList());
        check(listed.size() == 2 && listed.containsAll(List.of("바닥이 좋아요", "경기 리뷰")), "match tab lists both kinds once: " + listed);
        check(matches.getVenueReviews("학교", "링크로 1").isEmpty() && matches.getVenueReviews("전체", "없는 곳").isEmpty(), "same filters");
        Venue found = links.venue("링크 체육관", "서울 링크로 1", null, null, null, as(null));
        check(found.reviews.size() == 2 && found.reviews.stream().noneMatch(row -> row.mine || row.id != null)
                && found.clubs.size() == 1, "public place lookup");
        check(links.venue("링크체육관", null, "777", null, null, as("link_mate")).reviews.stream().anyMatch(row -> row.mine && row.id != null), "own review can be deleted");
        check(links.venue("링크 체육관", "부산 다른로 9", null, 35.1, 129.0, as(null)).reviews.isEmpty(), "same name elsewhere is another place");
        rejected(HttpStatus.BAD_REQUEST, "name alone", () -> links.venue("링크 체육관", null, null, null, null, as(null)));
        VenueInfo unknown = new VenueInfo();
        unknown.name = gym.name;
        check(!VenuePlaceService.same(gym, unknown) && !VenuePlaceService.same(gym, place("778", gym.name, gym.address, 37.5, 127.0))
                && VenuePlaceService.same(gym, place("", "링크체육관", "지번 1-1", 37.5005, 127.0)), "place identity");
        // Another visit to the same place on another day keeps its own review.
        long visit = publicMatch(matches, "link_mate", Instant.now().minus(96, ChronoUnit.HOURS));
        check(matches.listMatches(as("link_mate")).stream().anyMatch(row -> row.getId() == visit && row.isCanReview())
                && Boolean.TRUE.equals(matches.submitReview(visit, matchReview, as("link_mate")).get("ok")), "another day, another review");
        long mine = links.view(Target.EVENT, event, as("link_mate")).review.mine.id;
        rejected(HttpStatus.NOT_FOUND, "delete someone else's review", () -> links.deleteReview(mine, as("link_host")));

        jdbc.update("INSERT INTO group_club_event (club_id, title, starts_at_utc, ends_at_utc, venue) "
                + "VALUES (?, 'running', UTC_TIMESTAMP(3) - INTERVAL 1 HOUR, UTC_TIMESTAMP(3) + INTERVAL 1 HOUR, 'x')", club);
        jdbc.update("INSERT INTO group_club_attendance (event_id, actor) SELECT MAX(id), 'user:link_mate' FROM group_club_event");
        var history = links.history(as("link_mate"));
        check(history.clubs.size() == 1 && history.clubs.get(0).events == 1 && history.clubs.get(0).present == 1, "club history");
        check(history.events.size() == 1 && history.events.get(0).checkIn == ClubCommunity.CheckInStatus.PRESENT, "attendance history");
        check(history.companions.size() == 1 && history.companions.get(0).name.equals("host") && history.companions.get(0).days == 1, "companions");
        check(history.matches.stream().anyMatch(row -> row.matchId == match && row.eventId == event), "linked matches");
        check(history.analyses.size() == 1 && history.analyses.get(0).aboutMe && history.analyses.get(0).activity.equals("played"), "analysis history");
        check(history.unavailable.isEmpty(), "every list was read");
        jdbc.execute("RENAME TABLE group_analysis_link TO group_analysis_link_off");
        try {
            var partial = links.history(as("link_mate"));
            check(partial.unavailable.equals(List.of("analyses")) && partial.analyses.isEmpty()
                    && partial.events.size() == 1 && !partial.matches.isEmpty(), "one unreadable list leaves the others: " + partial.unavailable);
        } finally {
            jdbc.execute("RENAME TABLE group_analysis_link_off TO group_analysis_link");
        }
        links.deleteReview(mine, as("link_mate"));
        jdbc.update("DELETE FROM venue_review WHERE content = 'repeated'");
        check(links.view(Target.EVENT, event, as("link_mate")).review.canWrite, "review again after deletion");
        jdbc.update("DELETE FROM analysis_job WHERE title = 'smash'");
        check(count("group_analysis_link WHERE id = ?", linked.id) == 0, "deleted analysis drops its link");
    }

    private static ClubCommunity.Event myEvent(ClubCommunityService clubs, String actor, long event) {
        return clubs.myEvents(actor).stream().map(row -> row.event).filter(row -> row.id == event).findFirst().orElseThrow();
    }

    private static com.rally.match.dto.MatchScoreDto score(int version) {
        var score = new com.rally.match.dto.MatchScoreDto();
        score.setMyScore(21); score.setOpponentScore(15); score.setSetScores(""); score.setVersion(version);
        return score;
    }

    /** Matches outside clubs: the session decides who acts, and the player limit holds under load. */
    private static void ordinary(MatchController matches, long singles, Instant start) throws Exception {
        rejected(HttpStatus.CONFLICT, "singles is full", () -> matches.joinMatch(singles, null, as("link_stranger")));
        rejected(HttpStatus.UNAUTHORIZED, "signed-out join", () -> matches.joinMatch(singles, "link_third", as(null)));
        rejected(HttpStatus.FORBIDDEN, "join as someone else", () -> matches.joinMatch(singles, "link_third", as("link_stranger")));
        rejected(HttpStatus.UNAUTHORIZED, "signed-out cancel", () -> matches.cancelJoin(singles, "link_mate", as(null)));
        rejected(HttpStatus.FORBIDDEN, "cancel as someone else", () -> matches.cancelJoin(singles, "link_mate", as("link_stranger")));
        rejected(HttpStatus.UNAUTHORIZED, "signed-out delete", () -> matches.deleteMatch(singles, as(null)));
        rejected(HttpStatus.FORBIDDEN, "delete another host's match", () -> matches.deleteMatch(singles, as("link_mate")));
        MatchDto forged = new MatchDto();
        forged.setHostId("link_mate");
        rejected(HttpStatus.FORBIDDEN, "register as someone else", () -> matches.createMatch(forged, as("link_stranger")));
        rejected(HttpStatus.UNAUTHORIZED, "signed-out register", () -> matches.createMatch(forged, as(null)));
        check(matches.listMatches(as(null)).stream().noneMatch(row -> row.isJoined() || row.isCanReview()), "visitors have no participation");
        matches.cancelJoin(singles, null, as("link_mate"));
        matches.joinMatch(singles, null, as("link_mate"));

        long race = publicMatch(matches, "link_host", start);
        var pool = java.util.concurrent.Executors.newFixedThreadPool(4);
        try {
            var tries = new java.util.ArrayList<java.util.concurrent.Callable<Void>>();
            for (String person : List.of("link_mate", "link_third", "link_staff", "link_guest")) {
                tries.add(() -> {
                    try { matches.joinMatch(race, null, as(person)); } catch (ResponseStatusException full) { /* One of them wins. */ }
                    return null;
                });
            }
            for (var result : pool.invokeAll(tries)) result.get();
        } finally {
            pool.shutdown();
        }
        check(count("match_participant WHERE match_id = ?", race) == 2, "simultaneous joins stay within two players");
        matches.saveScore(race, score(0), as("link_host"));
        rejected(HttpStatus.CONFLICT, "scored public match stays", () -> matches.deleteMatch(race, as("link_host")));
        long alone = publicMatch(matches, "link_host", start);
        matches.saveScore(alone, score(0), as("link_host"));
        matches.deleteMatch(alone, as("link_host"));
        check(count("match_entry WHERE id = ?", alone) == 0, "a match nobody else joined is the host's own");
    }

    private static NewAnalysis own(String video) {
        NewAnalysis input = new NewAnalysis();
        input.videoId = video;
        return input;
    }

    private static ActivityLinkController.Choice choice(boolean value) {
        var choice = new ActivityLinkController.Choice();
        choice.value = value;
        return choice;
    }

    private static void recruitments(RecruitmentService posts, RecruitmentApplicationService applying, ActivityLinkController links,
            MatchController matches, PartnerService partners, Instant start, VenueInfo gym) {
        String mate = "user:link_mate", guest = "user:link_guest";
        long first = partnerPost(posts, mate, "partner", start, gym);
        rejected(HttpStatus.FORBIDDEN, "applicant before approval", () -> links.view(Target.RECRUITMENT, first, as("link_guest")));
        applying.apply(first, guest, null);
        long application = applying.activity(first, mate).applicants.get(0).id;
        applying.decide(first, application, mate, Status.APPROVED);
        View view = links.view(Target.RECRUITMENT, first, as("link_guest"));
        check(view.canAddMatch, "confirmed partner may register");
        long match = links.addMatch(Target.RECRUITMENT, first, game("pair", start, key(view, "mate")), as("link_guest")).matches.get(0).match.getId();
        check(!listed(matches, match, null) && listed(matches, match, "link_mate"), "recruitment match is private too");
        check(links.venue(gym.name, gym.address, null, null, null, as(null)).recruitments.stream().anyMatch(post -> post.id == first), "full post stays visible for the waiting list");
        rejected(HttpStatus.CONFLICT, "no earlier partner", () -> partners.invite(mate, first, first));
        long again = partnerPost(posts, mate, "rematch", start, gym);
        partners.invite(mate, first, again);
        partners.invite(mate, first, again);
        check(count("group_inbox WHERE actor = ? AND title LIKE '이전 파트너의 새 모집%'", guest) == 1, "one invitation");
        rejected(HttpStatus.FORBIDDEN, "invite to someone else's post", () -> partners.invite(guest, first, again));
        check(applying.activity(again, guest).myStatus == null, "invitation confirms nobody");
        check(links.history(as("link_guest")).recruitments.get(0).partners.equals(List.of("mate")), "partner history");
        applying.cancel(first, guest);
        check(count("match_entry WHERE id = ?", match) == 0, "partner cancels");
        long gone = partnerPost(posts, mate, "deleted", start, gym);
        applying.apply(gone, guest, null);
        applying.decide(gone, applying.activity(gone, mate).applicants.get(0).id, mate, Status.APPROVED);
        links.addMatch(Target.RECRUITMENT, gone, game("gone", start, key(links.view(Target.RECRUITMENT, gone, as("link_mate")), "guest")), as("link_mate"));
        posts.changeState(gone, Lifecycle.CANCELLED, mate);
        check(count("group_match_link WHERE recruitment_id = ?", gone) == 0 && count("match_entry WHERE title = 'gone'") == 0, "cancelled recruitment");
    }

    private static long partnerPost(RecruitmentService posts, String actor, String title, Instant start, VenueInfo gym) {
        var input = new RecruitmentDto.CreateRequest();
        input.title = title; input.type = RecruitmentDto.Type.PARTNER; input.capacity = 1;
        input.startsAt = start.toString(); input.location = gym.name; input.venueInfo = gym; input.format = "SINGLES";
        return posts.create(input, actor).id;
    }
}
