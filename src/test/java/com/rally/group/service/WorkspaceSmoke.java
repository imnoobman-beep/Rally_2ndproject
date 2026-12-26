package com.rally.group.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.group.dao.*;
import com.rally.group.dto.ClubBoard;
import com.rally.group.dto.ClubCommunity;
import com.rally.group.exception.GroupActionException;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Base64;
import javax.imageio.ImageIO;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.support.TransactionTemplate;

/** Run only through the isolated MySQL verification script. No user database access. */
public final class WorkspaceSmoke {
    private static final String OWNER = "user:phase3_owner", MEMBER = "user:phase3_member", OTHER = "user:phase3_other";

    private static void check(boolean result, String label) {
        if (!result) throw new AssertionError(label);
    }

    private static void rejected(HttpStatus status, Runnable action) {
        try { action.run(); throw new AssertionError("Expected " + status); }
        catch (GroupActionException ex) { check(ex.status == status, "Wrong status " + ex.status); }
    }

    private static long memberId(ClubCommunityService clubs, long id, String owner, String name) {
        return clubs.view(id, owner).memberProfiles.stream().filter(m -> m.name.equals(name)).findFirst().orElseThrow().id;
    }

    private static int alerts(JdbcTemplate jdbc, String actor, String title) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM group_inbox WHERE actor=? AND title LIKE CONCAT(?, '%')", Integer.class, actor, title);
    }

    private static void management(JdbcTemplate jdbc, ClubCommunityService clubs, ClubBoardService board,
            ClubFinanceService finance, TransactionTemplate tx) {
        String chief = "user:m_chief", next = "user:m_next", twin = "user:m_twin", guest = "user:m_guest", waiting = "user:m_wait";
        jdbc.update("INSERT INTO member(id,pw,nickname,name) VALUES ('m_chief','x','회장','-'),('m_next','x','민수','-'),('m_twin','x','민수','-'),('m_guest','x','손님','-')");
        var info = new com.rally.group.dto.ClubDto.Input();
        info.name = "management"; info.region = "test"; info.venue = "court"; info.schedule = "weekly";
        long id = clubs.save(null, chief, info).id;
        var recruitmentDao = new RecruitmentDao(jdbc);
        var applications = new RecruitmentApplicationDao(jdbc);
        var posts = new RecruitmentService(recruitmentDao, applications, new ClubCommunityDao(jdbc), clubs, new GroupAlertDao(jdbc),
                new MatchLinkService(new ActivityLinkDao(jdbc), new GroupAlertDao(jdbc)), tx);
        var applying = new RecruitmentApplicationService(posts, applications, clubs, new ClubCommunityDao(jdbc), new GroupAlertDao(jdbc),
                new MatchLinkService(new ActivityLinkDao(jdbc), new GroupAlertDao(jdbc)));
        String soon = Instant.now().plus(5, ChronoUnit.DAYS).toString();
        var memberPost = new com.rally.group.dto.RecruitmentDto.CreateRequest();
        memberPost.title = "join us"; memberPost.type = com.rally.group.dto.RecruitmentDto.Type.MEMBER;
        memberPost.capacity = 5; memberPost.location = "court"; memberPost.startsAt = soon; memberPost.clubId = id;
        long joinPost = posts.create(memberPost, chief).id;
        applying.apply(joinPost, next, " 잘 부탁드려요 ");
        check(clubs.view(id, chief).requests.get(0).message.equals("잘 부탁드려요")
                && applying.activity(joinPost, chief).applicants.get(0).message.equals("잘 부탁드려요"), "join message");
        applying.decide(joinPost, clubs.view(id, chief).requests.get(0).id, chief, com.rally.group.dto.RecruitmentActivity.Status.APPROVED);
        clubs.join(id, twin, null);
        clubs.decide(id, clubs.view(id, chief).requests.get(0).id, chief, true);

        // Notices
        var noticed = clubs.addNotice(id, chief, "first", "body").notices.get(0);
        check(noticed.createdAt != null && noticed.editedAt == null, "notice date");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.editNotice(id, noticed.id, next, "x", "y"));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.deleteNotice(id, noticed.id, next));
        rejected(HttpStatus.BAD_REQUEST, () -> clubs.editNotice(id, noticed.id, chief, " ", "y"));
        var changed = clubs.editNotice(id, noticed.id, chief, "second", "new").notices.get(0);
        check(changed.id == noticed.id && changed.title.equals("second") && changed.editedAt != null
                && changed.createdAt.equals(noticed.createdAt), "notice edit");
        long foreign = jdbc.queryForObject("SELECT MIN(id) FROM group_club_notice", Long.class);
        check(foreign != noticed.id, "legacy notice belongs to another club");
        rejected(HttpStatus.NOT_FOUND, () -> clubs.editNotice(id, foreign, chief, "x", "y"));
        rejected(HttpStatus.NOT_FOUND, () -> clubs.deleteNotice(id, foreign, chief));
        check(clubs.deleteNotice(id, noticed.id, chief).notices.isEmpty(), "notice delete");
        rejected(HttpStatus.NOT_FOUND, () -> clubs.deleteNotice(id, noticed.id, chief));

        // Handover. Same nicknames are told apart for the owner only.
        check(clubs.view(id, twin).memberProfiles.stream().filter(m -> m.name.equals("민수")).count() == 2, "plain names for members");
        long nextId = memberId(clubs, id, chief, "민수 (m_***t)");
        memberId(clubs, id, chief, "민수 (m_***n)");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.handOver(id, nextId, next));
        rejected(HttpStatus.CONFLICT, () -> clubs.handOver(id, -1, chief));
        var after = clubs.handOver(id, nextId, chief);
        check(after.membership == ClubCommunity.Membership.MEMBER && after.memberProfiles.size() == 3, "former owner stays a member");
        check(clubs.view(id, next).membership == ClubCommunity.Membership.OWNER
                && clubs.view(id, next).memberProfiles.stream().filter(m -> m.owner).count() == 1, "one new owner");
        check(jdbc.queryForObject("SELECT COUNT(*) FROM group_club_member WHERE club_id=? AND status='MEMBER'", Integer.class, id) == 2, "no duplicate roster row");
        check(applying.activity(joinPost, next).owner && !applying.activity(joinPost, chief).owner, "posts follow the owner");
        check(applying.activity(joinPost, next).applicants.get(0).status == com.rally.group.dto.RecruitmentActivity.Status.APPROVED, "application history kept");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.addNotice(id, chief, "x", "y"));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.close(id, chief));
        check(alerts(jdbc, next, "동호회 운영자로") == 1 && alerts(jdbc, twin, "동호회 운영자가") == 1
                && alerts(jdbc, next, "동호회 운영자가") == 0 && alerts(jdbc, chief, "동호회 운영자가") == 0, "handover alerts");
        clubs.handOver(id, memberId(clubs, id, next, "회장"), next);
        check(clubs.view(id, chief).membership == ClubCommunity.Membership.OWNER
                && clubs.view(id, next).membership == ClubCommunity.Membership.MEMBER
                && clubs.view(id, chief).memberProfiles.size() == 3, "handed back");

        // Closing
        var event = new ClubCommunity.EventInput();
        event.title = "last game"; event.venue = "court"; event.startsAt = soon; event.capacity = 8;
        long eventId = clubs.addEvent(id, chief, event).events.get(0).id;
        clubs.attend(id, eventId, twin, true);
        jdbc.update("INSERT INTO group_club_event(club_id,title,starts_at_utc,venue) VALUES (?, 'past game', UTC_TIMESTAMP(3) - INTERVAL 1 DAY, 'court')", id);
        long past = jdbc.queryForObject("SELECT MAX(id) FROM group_club_event", Long.class);
        jdbc.update("INSERT INTO group_club_attendance(event_id,actor) VALUES (?,?)", past, twin);
        var guestPost = new com.rally.group.dto.RecruitmentDto.CreateRequest();
        guestPost.title = "guest wanted"; guestPost.type = com.rally.group.dto.RecruitmentDto.Type.GUEST;
        guestPost.capacity = 2; guestPost.clubId = id; guestPost.eventId = eventId;
        long guestId = posts.create(guestPost, chief).id;
        applying.apply(guestId, guest, null);
        clubs.join(id, waiting, null);
        clubs.addNotice(id, chief, "kept notice", "body");
        var write = new ClubBoard.Input(); write.category = ClubBoard.Category.GENERAL; write.title = "kept"; write.body = "text";
        long postId = board.save(id, null, twin, write).post.id;
        var charge = new com.rally.group.dto.ClubFinance.ChargeInput();
        var today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul"));
        charge.month = java.time.YearMonth.from(today).toString(); charge.dueOn = today.plusDays(5).toString(); charge.amount = 1000;
        finance.issue(id, chief, charge);
        jdbc.update("INSERT INTO group_saved_club(actor,club_id) VALUES (?,?)", guest, id);
        jdbc.update("INSERT INTO group_proximity_lease(token,club_id,actor,issued_at_ms,expires_at_ms) VALUES ('aaaaaaaaaaaaaaaa',NULL,?,1,?)",
                twin, System.currentTimeMillis() + 600000);
        var directory = new ClubDao(jdbc);
        java.util.function.BooleanSupplier listed = () -> directory.search(guest, "management", "", 0, "", null, false, "").size() == 1;
        check(listed.getAsBoolean() && directory.saved(guest).size() == 1, "listed before closing");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.close(id, twin));

        var closed = clubs.close(id, chief);
        check(closed.closed && closed.events.stream().filter(e -> e.id == eventId).findFirst().orElseThrow().cancelled
                && !closed.events.stream().filter(e -> e.id == past).findFirst().orElseThrow().cancelled, "only future events cancelled");
        check(!listed.getAsBoolean() && directory.saved(guest).isEmpty(), "hidden from public lists");
        check(directory.mine(twin, false).get(0).closed && directory.find(id, guest).orElseThrow().closed, "still in my clubs");
        check(recruitmentDao.upcoming().stream().noneMatch(p -> p.clubId != null && p.clubId == id), "posts hidden");
        check(recruitmentDao.findForClub(id).stream().allMatch(p -> p.isCancelled()), "posts cancelled");
        check(applying.activity(guestId, guest).myStatus == com.rally.group.dto.RecruitmentActivity.Status.CANCELLED, "guest cancelled");
        check(clubs.view(id, waiting).membership == ClubCommunity.Membership.CANCELLED, "pending join cancelled");
        check(alerts(jdbc, twin, "동호회 운영 종료") == 1 && alerts(jdbc, waiting, "동호회 운영 종료") == 1
                && alerts(jdbc, guest, "연결된 일정 취소") == 1 && alerts(jdbc, guest, "모집 신청 취소") == 0
                && alerts(jdbc, chief, "동호회 운영 종료") == 0, "closing alerts once each");
        check(jdbc.queryForObject("SELECT COUNT(*) FROM group_proximity_lease WHERE actor=? AND stopped_at_ms IS NULL", Integer.class, twin) == 1, "recognition belongs to the account, not the club");
        check(clubs.view(id, twin).notices.size() == 1 && board.detail(id, postId, twin).post.title.equals("kept"), "records readable");
        long line = finance.view(id, twin, charge.month).charges.get(0).id;
        finance.markPaid(id, line, chief, true);
        check(finance.view(id, twin, charge.month).charges.get(0).paidAt != null, "settlement after closing");
        rejected(HttpStatus.CONFLICT, () -> clubs.close(id, chief));
        rejected(HttpStatus.CONFLICT, () -> clubs.join(id, waiting, null));
        rejected(HttpStatus.CONFLICT, () -> clubs.save(id, chief, info));
        rejected(HttpStatus.CONFLICT, () -> clubs.addNotice(id, chief, "x", "y"));
        rejected(HttpStatus.CONFLICT, () -> clubs.addEvent(id, chief, event));
        rejected(HttpStatus.CONFLICT, () -> board.save(id, null, twin, write));
        rejected(HttpStatus.CONFLICT, () -> board.comment(id, postId, twin, "x"));
        rejected(HttpStatus.CONFLICT, () -> posts.create(memberPost, chief));
        charge.month = java.time.YearMonth.from(today).plusMonths(1).toString();
        rejected(HttpStatus.CONFLICT, () -> finance.issue(id, chief, charge));
        check(clubs.leave(id, twin).membership == ClubCommunity.Membership.CANCELLED, "leave after closing");
    }

    private static void talk(JdbcTemplate jdbc, ClubCommunityService clubs, TransactionTemplate tx) {
        String host = "user:t_host", one = "user:t_one", two = "user:t_two";
        jdbc.update("INSERT INTO member(id,pw,nickname,name) VALUES ('t_host','x','주최','-'),('t_one','x','하나','-'),('t_two','x','둘','-')");
        var alerts = new GroupAlertDao(jdbc);
        var applications = new RecruitmentApplicationDao(jdbc);
        var posts = new RecruitmentService(new RecruitmentDao(jdbc), applications, new ClubCommunityDao(jdbc), clubs, alerts,
                new MatchLinkService(new ActivityLinkDao(jdbc), new GroupAlertDao(jdbc)), tx);
        var applying = new RecruitmentApplicationService(posts, applications, clubs, new ClubCommunityDao(jdbc), alerts,
                new MatchLinkService(new ActivityLinkDao(jdbc), alerts));
        var talks = new RecruitmentTalkService(posts, applications, new RecruitmentTalkDao(jdbc), alerts);
        var personal = new GroupPersonalService(new ClubDao(jdbc), new RecruitmentDao(jdbc), new GroupFavoriteDao(jdbc), alerts);
        var approve = com.rally.group.dto.RecruitmentActivity.Status.APPROVED;
        var input = new com.rally.group.dto.RecruitmentDto.CreateRequest();
        input.title = "pickup"; input.type = com.rally.group.dto.RecruitmentDto.Type.PICKUP; input.capacity = 4;
        input.location = "court"; input.startsAt = Instant.now().plus(5, ChronoUnit.DAYS).toString();
        long id = posts.create(input, host).id;

        rejected(HttpStatus.BAD_REQUEST, () -> applying.apply(id, one, "가".repeat(201)));
        applying.apply(id, one, "초보예요");
        applying.apply(id, two, "  ");
        var applicants = applying.activity(id, host).applicants;
        check(applicants.get(0).message.equals("초보예요") && applicants.get(1).message == null, "application messages");
        check(applying.activity(id, one).applicants.isEmpty(), "messages only for the author");
        applying.cancel(id, one);
        applying.apply(id, one, "다시 신청");
        check(applying.activity(id, host).applicants.get(0).message.equals("다시 신청"), "message replaced on reapply");
        check(personal.unread(host) == 3, "unread applications");

        check(!applying.activity(id, host).canTalk, "nobody confirmed yet");
        rejected(HttpStatus.FORBIDDEN, () -> talks.view(id, one, null));
        applying.decide(id, applicants.get(0).id, host, approve);
        check(applying.activity(id, host).canTalk && applying.activity(id, one).canTalk
                && !applying.activity(id, two).canTalk && !applying.activity(id, null).canTalk, "who can talk");
        rejected(HttpStatus.FORBIDDEN, () -> talks.view(id, two, null));
        rejected(HttpStatus.FORBIDDEN, () -> talks.write(id, two, "hi"));
        rejected(HttpStatus.BAD_REQUEST, () -> talks.write(id, one, " "));
        rejected(HttpStatus.BAD_REQUEST, () -> talks.write(id, one, "a".repeat(501)));
        talks.write(id, host, "정문에서 만나요");
        talks.write(id, host, "6시까지요");
        check(personal.unread(one) == 2 && alerts(jdbc, one, "새 대화") == 1 && alerts(jdbc, two, "새 대화") == 0
                && alerts(jdbc, host, "새 대화") == 0, "one alert per conversation");
        check(alerts.inbox(one, null).get(0).title.startsWith("새 대화") && alerts.inbox(one, null).get(0).recruitmentId == id, "alert on top");
        var seen = talks.view(id, one, null);
        check(seen.participants.equals(java.util.List.of("주최", "하나")) && seen.messages.size() == 2 && seen.canWrite
                && seen.messages.get(0).body.equals("정문에서 만나요") && seen.messages.get(0).author.equals("주최")
                && !seen.messages.get(0).mine, "conversation order and names");
        check(personal.unread(one) == 1, "opening the conversation reads its alert only");
        talks.write(id, host, "주차 가능");
        check(personal.unread(one) == 2 && alerts(jdbc, one, "새 대화") == 1, "alert returns for a new message");
        long hostMessage = seen.messages.get(0).id;
        rejected(HttpStatus.NOT_FOUND, () -> talks.delete(id, hostMessage, one));
        check(talks.delete(id, hostMessage, host).messages.size() == 2, "own message deleted");
        for (int index = 0; index < 55; index++) talks.write(id, one, "m" + index);
        var latest = talks.view(id, one, null).messages;
        var earlier = talks.view(id, one, latest.get(0).id).messages;
        check(latest.size() == 50 && latest.get(49).body.equals("m54") && earlier.size() == 7
                && earlier.get(6).id < latest.get(0).id, "pages");
        applying.cancel(id, one);
        rejected(HttpStatus.FORBIDDEN, () -> talks.view(id, one, null));
        applying.decide(id, applicants.get(1).id, host, approve);
        // Started posts stay open for follow-up; removed ones become read-only.
        jdbc.update("UPDATE group_recruitment SET starts_at_utc = UTC_TIMESTAMP(3) - INTERVAL 1 DAY WHERE id=?", id);
        talks.write(id, two, "수고하셨어요");
        posts.changeState(id, com.rally.group.dto.RecruitmentDto.Lifecycle.DELETED, host);
        check(!talks.view(id, two, null).canWrite, "deleted post is read-only");
        rejected(HttpStatus.CONFLICT, () -> talks.write(id, two, "x"));
        personal.read(two, null);
        check(personal.unread(two) == 0, "all read");
    }

    private static ClubCommunity.Event event(ClubCommunityService clubs, long id, long eventId, String actor) {
        return clubs.view(id, actor).events.stream().filter(e -> e.id == eventId).findFirst().orElseThrow();
    }

    private static void rolesAndWaiting(JdbcTemplate jdbc, ClubCommunityService clubs, ClubBoardService board,
            ClubFinanceService finance, TransactionTemplate tx) {
        String chief = "user:w_chief", staff = "user:w_staff", a = "user:w_a", b = "user:w_b", c = "user:w_c",
                guest = "user:w_guest", late = "user:w_late";
        for (String actor : new String[]{chief, staff, a, b, c, guest, late}) {
            jdbc.update("INSERT INTO member(id,pw,nickname,name) VALUES (?,'x',?,'-')", actor.substring(5), actor.substring(7));
        }
        // Level: optional values, fixed grade list, no future year.
        var levels = new MemberLevelService(new MemberLevelDao(jdbc));
        check(levels.view(a).localGrade == null && levels.view(a).playingSince == null, "empty level");
        int year = java.time.Year.now(java.time.ZoneId.of("Asia/Seoul")).getValue();
        var level = new com.rally.group.dto.MemberLevel();
        level.localGrade = "C"; level.nationalGrade = "D"; level.playingSince = year - 3;
        check(levels.save(a, level).playingSince == year - 3, "level saved");
        var broken = new com.rally.group.dto.MemberLevel();
        broken.localGrade = "Z";
        rejected(HttpStatus.BAD_REQUEST, () -> levels.save(a, broken));
        broken.localGrade = ""; broken.playingSince = year + 1;
        rejected(HttpStatus.BAD_REQUEST, () -> levels.save(a, broken));
        rejected(HttpStatus.NOT_FOUND, () -> levels.view("user:w_nobody"));
        var fresh = new com.rally.group.dto.MemberLevel();
        fresh.playingSince = year;
        levels.save(guest, fresh);

        var info = new com.rally.group.dto.ClubDto.Input();
        info.name = "waiting"; info.region = "test"; info.venue = "court"; info.schedule = "weekly";
        long id = clubs.save(null, chief, info).id;
        for (String actor : new String[]{staff, a, b, c}) clubs.join(id, actor, null);
        check(clubs.view(id, chief).requests.stream().filter(m -> m.name.equals("a")).findFirst().orElseThrow()
                .level.equals("지역 C · 전국 D · 구력 3년"), "request level");
        for (var request : clubs.view(id, chief).requests) clubs.decide(id, request.id, chief, true);
        check(clubs.view(id, b).memberProfiles.stream().filter(m -> m.name.equals("a")).findFirst().orElseThrow().level != null
                && clubs.view(id, b).memberProfiles.stream().filter(m -> m.name.equals("b")).findFirst().orElseThrow().level == null, "roster level");

        // Staff: only the owner appoints, staff run the day-to-day work but not the club itself.
        long staffId = memberId(clubs, id, chief, "staff"), aId = memberId(clubs, id, chief, "a");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.addNotice(id, staff, "x", "y"));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.appoint(id, staffId, a, true));
        clubs.appoint(id, staffId, chief, true);
        clubs.appoint(id, staffId, chief, true);
        check(alerts(jdbc, staff, "동호회 운영진으로") == 1, "appointed once");
        var seen = clubs.view(id, staff);
        check(seen.staff && seen.membership == ClubCommunity.Membership.MEMBER && !clubs.view(id, chief).staff
                && !clubs.view(id, a).staff && seen.memberProfiles.stream().allMatch(m -> m.id == null)
                && seen.memberProfiles.get(1).staff, "staff view");
        clubs.join(id, late, "안녕하세요");
        check(alerts(jdbc, staff, "새 동호회 가입 신청") == 1 && alerts(jdbc, a, "새 동호회 가입 신청") == 0, "staff hear about requests");
        check(clubs.view(id, a).requests.isEmpty(), "requests hidden from members");
        clubs.decide(id, clubs.view(id, staff).requests.get(0).id, staff, false);
        clubs.addNotice(id, staff, "from staff", "body");
        var write = new ClubBoard.Input(); write.category = ClubBoard.Category.GENERAL; write.title = "post"; write.body = "text";
        long postId = board.save(id, null, a, write).post.id;
        rejected(HttpStatus.FORBIDDEN, () -> board.delete(id, postId, b));
        rejected(HttpStatus.FORBIDDEN, () -> board.save(id, postId, staff, write));
        board.delete(id, postId, staff);
        rejected(HttpStatus.FORBIDDEN, () -> clubs.appoint(id, aId, staff, true));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.removeMember(id, aId, staff));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.handOver(id, aId, staff));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.close(id, staff));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.save(id, staff, info));
        var charge = new com.rally.group.dto.ClubFinance.ChargeInput();
        charge.month = java.time.YearMonth.now().toString(); charge.amount = 1000;
        charge.dueOn = java.time.LocalDate.now().plusDays(5).toString();
        rejected(HttpStatus.FORBIDDEN, () -> finance.issue(id, staff, charge));
        check(!finance.view(id, staff, null).manager, "finance stays with the owner");

        // Event waiting: first come, first served, and only while the event is full.
        String soon = Instant.now().plus(5, ChronoUnit.DAYS).truncatedTo(ChronoUnit.MILLIS).toString();
        var input = new ClubCommunity.EventInput();
        input.title = "full game"; input.venue = "court"; input.startsAt = soon; input.capacity = 1;
        long eventId = clubs.addEvent(id, staff, input).events.get(0).id;
        rejected(HttpStatus.CONFLICT, () -> clubs.waitFor(id, eventId, a, true));
        clubs.attend(id, eventId, chief, true);
        rejected(HttpStatus.CONFLICT, () -> clubs.waitFor(id, eventId, chief, true));
        rejected(HttpStatus.FORBIDDEN, () -> clubs.waitFor(id, eventId, guest, true));
        for (String actor : new String[]{a, b, c, c}) clubs.waitFor(id, eventId, actor, true);
        var waited = event(clubs, id, eventId, b);
        check(waited.waitlist == 3 && waited.waitingPosition == 2 && !waited.attending
                && event(clubs, id, eventId, chief).waitingPosition == 0, "waiting order");
        clubs.attend(id, eventId, chief, false);
        check(event(clubs, id, eventId, a).attending && event(clubs, id, eventId, a).waitingPosition == 0
                && event(clubs, id, eventId, b).waitingPosition == 1 && event(clubs, id, eventId, b).attendees == 1
                && alerts(jdbc, a, "대기하던 일정 참석 확정") == 1, "first in line confirmed");
        rejected(HttpStatus.CONFLICT, () -> clubs.attend(id, eventId, chief, true));
        clubs.waitFor(id, eventId, b, false);
        clubs.waitFor(id, eventId, b, true);
        check(event(clubs, id, eventId, b).waitingPosition == 2, "rejoining goes to the end");
        clubs.removeMember(id, aId, chief);
        check(event(clubs, id, eventId, c).attending && event(clubs, id, eventId, b).waitingPosition == 1, "leaving member frees a place");
        input.capacity = 2;
        clubs.editEvent(id, eventId, staff, input);
        check(event(clubs, id, eventId, b).attending && event(clubs, id, eventId, b).waitlist == 0, "larger capacity fills up");
        clubs.waitFor(id, eventId, chief, true);
        clubs.waitFor(id, eventId, staff, true);
        clubs.leave(id, staff);
        check(event(clubs, id, eventId, chief).waitlist == 1, "leaving also stops waiting");
        clubs.join(id, staff, null);
        clubs.decide(id, clubs.view(id, chief).requests.get(0).id, chief, true);
        check(!clubs.view(id, staff).staff, "staff role ends with membership");
        jdbc.update("UPDATE group_club_event_rules SET deadline_utc = UTC_TIMESTAMP(3) - INTERVAL 1 HOUR WHERE event_id=?", eventId);
        clubs.attend(id, eventId, b, false);
        check(!event(clubs, id, eventId, chief).attending && event(clubs, id, eventId, chief).waitlist == 1, "no confirmation after the deadline");
        clubs.waitFor(id, eventId, chief, false);
        rejected(HttpStatus.CONFLICT, () -> clubs.waitFor(id, eventId, chief, true));

        // Guest place on a linked event: a waiting member goes first, then the author hears about waiting guests.
        var alerts = new GroupAlertDao(jdbc);
        var applications = new RecruitmentApplicationDao(jdbc);
        var posts = new RecruitmentService(new RecruitmentDao(jdbc), applications, new ClubCommunityDao(jdbc), clubs, alerts,
                new MatchLinkService(new ActivityLinkDao(jdbc), new GroupAlertDao(jdbc)), tx);
        var applying = new RecruitmentApplicationService(posts, applications, clubs, new ClubCommunityDao(jdbc), alerts,
                new MatchLinkService(new ActivityLinkDao(jdbc), alerts));
        var approve = com.rally.group.dto.RecruitmentActivity.Status.APPROVED;
        input.title = "guest game"; input.capacity = 2;
        long guestEvent = clubs.addEvent(id, chief, input).events.stream().filter(e -> e.title.equals("guest game")).findFirst().orElseThrow().id;
        var wanted = new com.rally.group.dto.RecruitmentDto.CreateRequest();
        wanted.title = "guest"; wanted.type = com.rally.group.dto.RecruitmentDto.Type.GUEST;
        wanted.capacity = 1; wanted.clubId = id; wanted.eventId = guestEvent;
        long guestPost = posts.create(wanted, chief).id;
        applying.apply(guestPost, guest, null);
        check(applying.activity(guestPost, chief).applicants.get(0).level.equals("구력 1년 미만"), "applicant level");
        applying.decide(guestPost, applying.activity(guestPost, chief).applicants.get(0).id, chief, approve);
        check(applying.activity(guestPost, late).canApply, "full post accepts waiting applicants");
        applying.apply(guestPost, late, "대기할게요");
        check(alerts(jdbc, chief, "새 대기 신청") == 1, "author told about waiting");
        long lateId = applying.activity(guestPost, chief).applicants.stream().filter(m -> m.name.equals("late")).findFirst().orElseThrow().id;
        rejected(HttpStatus.CONFLICT, () -> applying.decide(guestPost, lateId, chief, approve));
        clubs.attend(id, guestEvent, c, true);
        clubs.waitFor(id, guestEvent, b, true);
        applying.cancel(guestPost, guest);
        check(event(clubs, id, guestEvent, b).attending && alerts(jdbc, chief, "빈자리 발생") == 0, "member first, no place left for guests");
        clubs.attend(id, guestEvent, b, false);
        applying.decide(guestPost, lateId, chief, approve);
        applying.apply(guestPost, guest, null);
        applying.cancel(guestPost, late);
        check(alerts(jdbc, chief, "빈자리 발생 · 대기 1명") == 1, "author told about the free place");
        applying.decide(guestPost, applying.activity(guestPost, chief).applicants.get(0).id, chief, approve);
        clubs.waitFor(id, guestEvent, b, true);
        posts.changeState(guestPost, com.rally.group.dto.RecruitmentDto.Lifecycle.CANCELLED, chief);
        check(event(clubs, id, guestEvent, b).attending, "cancelled guest post frees a place");
        clubs.waitFor(id, guestEvent, chief, true);
        clubs.cancelEvent(id, guestEvent, chief);
        check(event(clubs, id, guestEvent, chief).waitlist == 0, "cancelled event has no waiting list");

        // Closed posts do not take waiting applications.
        var pickup = new com.rally.group.dto.RecruitmentDto.CreateRequest();
        pickup.title = "small"; pickup.type = com.rally.group.dto.RecruitmentDto.Type.PICKUP; pickup.capacity = 1;
        pickup.location = "court"; pickup.startsAt = soon;
        long small = posts.create(pickup, chief).id;
        applying.apply(small, a, null);
        applying.decide(small, applying.activity(small, chief).applicants.get(0).id, chief, approve);
        check(applying.activity(small, b).canApply && !applying.activity(small, null).canApply, "waiting needs a login");
        posts.changeState(small, com.rally.group.dto.RecruitmentDto.Lifecycle.CLOSED, chief);
        rejected(HttpStatus.CONFLICT, () -> applying.apply(small, b, null));

        // A handed over club keeps no stale staff mark for the new owner.
        clubs.appoint(id, memberId(clubs, id, chief, "staff"), chief, true);
        clubs.handOver(id, memberId(clubs, id, chief, "staff"), chief);
        check(!clubs.view(id, staff).staff && !clubs.view(id, chief).staff
                && clubs.view(id, staff).memberProfiles.stream().noneMatch(m -> m.staff), "handover clears staff");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.addNotice(id, chief, "x", "y"));
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 2 || !args[0].matches("jdbc:mysql://127\\.0\\.0\\.1:[0-9]+/rally\\?.+")) {
            throw new IllegalArgumentException("Isolated JDBC URL and data directory required");
        }
        var ds = new DriverManagerDataSource(args[0], "root", "");
        var jdbc = new JdbcTemplate(ds);
        String actual = jdbc.queryForObject("SELECT @@datadir", String.class);
        if (!java.nio.file.Paths.get(actual).toRealPath().equals(java.nio.file.Paths.get(args[1]).toRealPath())
                || !java.nio.file.Paths.get(actual).getParent().getFileName().toString().startsWith("rally-phase3-mysql-")) {
            throw new IllegalStateException("Not the isolated test database");
        }
        var tx = new TransactionTemplate(new DataSourceTransactionManager(ds));
        var clubs = new ClubCommunityService(new ClubDao(jdbc), new ClubCommunityDao(jdbc),
                new RecruitmentDao(jdbc), new RecruitmentApplicationDao(jdbc), new GroupAlertDao(jdbc),
                new MatchLinkService(new ActivityLinkDao(jdbc), new GroupAlertDao(jdbc)), tx);
        var board = new ClubBoardService(clubs, new ClubBoardDao(jdbc), tx);
        jdbc.update("INSERT INTO group_club (name,region,venue,schedule_label,description,owner) VALUES (?,?,?,?,?,?)",
                "phase3", "test", "court", "Saturday", "", OWNER);
        long id = jdbc.queryForObject("SELECT id FROM group_club WHERE owner = ?", Long.class, OWNER);
        jdbc.update("INSERT INTO group_club_member (club_id, actor, status) VALUES (?, ?, 'MEMBER')", id, MEMBER);
        check(clubs.view(id, MEMBER).memberProfiles.get(0).owner, "owner roster");
        check(clubs.view(id, OTHER).memberProfiles.isEmpty(), "private member roster");
        // Nickname, then real name, then a neutral label. The login ID never leaves the server.
        jdbc.update("INSERT INTO member(id,pw,nickname,name) VALUES ('phase3_owner','x','스매시','김운영'),('phase3_member','x',' ','박회원')");
        var names = clubs.view(id, OWNER);
        check(names.memberProfiles.get(0).name.equals("스매시") && names.memberProfiles.get(1).name.equals("박회원"), "display names");
        check(names.members.equals(java.util.List.of("스매시", "박회원")), "legacy member names");
        clubs.join(id, OTHER, null);
        check(clubs.view(id, OWNER).requests.get(0).name.equals("이전 회원"), "missing account label");
        clubs.leave(id, OTHER);

        Instant start = Instant.now().plus(3, ChronoUnit.DAYS).truncatedTo(ChronoUnit.MILLIS);
        var event = new ClubCommunity.EventInput();
        event.title = "phase3 test"; event.venue = "court"; event.startsAt = start.toString();
        event.endsAt = start.plus(2, ChronoUnit.HOURS).toString(); event.deadline = start.toString();
        event.capacity = 4; event.fee = 1000; event.repeatCount = 2;
        var created = clubs.addEvent(id, OWNER, event);
        check(created.events.size() == 2, "two occurrences");
        long eventId = created.events.get(0).id;
        check(Instant.parse(created.events.get(1).endsAt).equals(start.plus(7, ChronoUnit.DAYS).plus(2, ChronoUnit.HOURS)), "repeat end");
        clubs.addEvent(id, OWNER, event);
        check(clubs.view(id, OWNER).events.size() == 2, "retry idempotent");
        clubs.attend(id, eventId, MEMBER, true);
        clubs.attend(id, eventId, OWNER, true);
        event.title = "updated event"; event.repeatCount = 1;
        rejected(HttpStatus.FORBIDDEN, () -> clubs.editEvent(id, eventId, MEMBER, event));
        event.capacity = 1;
        rejected(HttpStatus.CONFLICT, () -> clubs.editEvent(id, eventId, OWNER, event));
        event.capacity = 4;
        event.endsAt = start.minus(1, ChronoUnit.HOURS).toString();
        rejected(HttpStatus.BAD_REQUEST, () -> clubs.editEvent(id, eventId, OWNER, event));
        event.endsAt = start.plus(3, ChronoUnit.HOURS).toString();
        var edited = clubs.editEvent(id, eventId, OWNER, event).events.get(0);
        check(edited.id == eventId && edited.attendees == 2 && edited.title.equals("updated event")
                && edited.endsAt.equals(event.endsAt), "edit preserves roster and identity");
        check(clubs.view(id, OWNER).events.get(1).title.equals("phase3 test"), "single occurrence edit");

        var input = new ClubBoard.Input(); input.category = ClubBoard.Category.GENERAL;
        input.title = "photo"; input.body = "test";
        var bytes = new ByteArrayOutputStream();
        ImageIO.write(new BufferedImage(1, 1, BufferedImage.TYPE_INT_RGB), "png", bytes);
        input.setImageBase64(Base64.getEncoder().encodeToString(bytes.toByteArray()));
        var post = board.save(id, null, MEMBER, input).post;
        check(post.hasImage && post.imageBase64 != null, "image persisted");
        check(post.author.equals("박회원") && board.list(id, OWNER, null, null).get(0).author.equals("박회원")
                && board.comment(id, post.id, OWNER, "hi").comments.get(0).author.equals("스매시"), "board names");
        check(clubs.view(id, OWNER).events.stream().filter(e -> e.id == eventId).findFirst().orElseThrow()
                .participants.equals(java.util.List.of("박회원", "스매시")), "participant names");
        check(clubs.checkIns(id, eventId, OWNER).get(0).name.equals("박회원"), "check-in names");
        check(board.list(id, MEMBER, null, null).get(0).hasImage
                && board.list(id, MEMBER, null, null).get(0).imageBase64 == null, "list metadata only");
        rejected(HttpStatus.FORBIDDEN, () -> board.detail(id, post.id, OTHER));
        rejected(HttpStatus.FORBIDDEN, () -> board.save(id, post.id, OWNER, input));
        var mapper = new ObjectMapper();
        var old = mapper.readValue("{\"category\":\"GENERAL\",\"title\":\"edit\",\"body\":\"text\"}", ClubBoard.Input.class);
        check(board.save(id, post.id, MEMBER, old).post.hasImage, "legacy edit keeps image");
        var remove = mapper.readValue("{\"category\":\"GENERAL\",\"title\":\"edit\",\"body\":\"text\",\"imageBase64\":null}", ClubBoard.Input.class);
        check(!board.save(id, post.id, MEMBER, remove).post.hasImage, "explicit removal");
        input.setImageBase64(Base64.getEncoder().encodeToString(new byte[]{1,2,3}));
        rejected(HttpStatus.BAD_REQUEST, () -> board.save(id, post.id, MEMBER, input));
        // Phase 4: operator-only member removal, finance integrity and reminder access.
        var finance = new ClubFinanceService(clubs, new ClubCommunityDao(jdbc), new ClubDao(jdbc),
                new ClubFinanceDao(jdbc), new GroupAlertDao(jdbc), tx);
        var charge = new com.rally.group.dto.ClubFinance.ChargeInput();
        var today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul"));
        charge.month = java.time.YearMonth.from(today).toString();
        charge.dueOn = today.plusDays(5).toString(); charge.amount = 1000;
        rejected(HttpStatus.FORBIDDEN, () -> finance.issue(id, MEMBER, charge));
        finance.issue(id, OWNER, charge);
        finance.issue(id, OWNER, charge);
        var finances = finance.view(id, OWNER, charge.month);
        check(finances.charges.stream().anyMatch(c -> c.member.equals("스매시")), "charge names");
        check(finances.charges.size() == 2 && finances.charges.get(0).period.equals(charge.month), "two snapshot charges, month metadata");
        charge.amount = 1100;
        rejected(HttpStatus.CONFLICT, () -> finance.issue(id, OWNER, charge));
        var personal = finance.view(id, MEMBER, charge.month);
        check(!personal.manager && personal.charges.size() == 1 && personal.balance == null, "finance scope");
        long line = personal.charges.get(0).id;
        finance.markPaid(id, line, OWNER, true);
        finance.markPaid(id, line, OWNER, true);
        var entry = new com.rally.group.dto.ClubFinance.EntryInput();
        entry.direction = com.rally.group.dto.ClubFinance.Direction.EXPENSE; entry.amount = 500;
        entry.title = "court"; entry.bookedOn = today.toString(); entry.requestKey = "0123456789abcdef0123456789abcdef";
        finance.addEntry(id, OWNER, entry);
        finance.addEntry(id, OWNER, entry);
        entry.amount = 600;
        rejected(HttpStatus.CONFLICT, () -> finance.addEntry(id, OWNER, entry));
        check(finance.view(id, OWNER, charge.month).balance == 500L, "cash totals exactly once");

        long membership = clubs.view(id, OWNER).memberProfiles.stream().filter(m -> !m.owner).findFirst().orElseThrow().id;
        check(clubs.view(id, MEMBER).memberProfiles.stream().allMatch(m -> m.id == null), "membership identifiers restricted");
        rejected(HttpStatus.FORBIDDEN, () -> clubs.removeMember(id, membership, MEMBER));
        rejected(HttpStatus.CONFLICT, () -> clubs.removeMember(id, -1, OWNER));
        // Historical participation and personal charge must survive removal.
        jdbc.update("INSERT INTO group_club_event(club_id,title,starts_at_utc,venue) VALUES (?, 'past', UTC_TIMESTAMP(3) - INTERVAL 1 DAY, 'court')", id);
        long past = jdbc.queryForObject("SELECT MAX(id) FROM group_club_event WHERE club_id = ?", Long.class, id);
        jdbc.update("INSERT INTO group_club_attendance(event_id,actor) VALUES (?,?)", past, MEMBER);
        // Legacy duplicate member/guest participation counts once in history and cost splitting.
        jdbc.update("INSERT INTO group_recruitment(title,recruitment_type,starts_at_utc,location_name,capacity) "
                + "VALUES ('legacy guest','GUEST',UTC_TIMESTAMP(3) - INTERVAL 1 DAY,'court',4)");
        long legacyPost = jdbc.queryForObject("SELECT MAX(id) FROM group_recruitment", Long.class);
        jdbc.update("INSERT INTO group_recruitment_rules(recruitment_id,event_id,deadline_utc,fee) "
                + "VALUES (?,?,UTC_TIMESTAMP(3) - INTERVAL 1 DAY,0)", legacyPost, past);
        jdbc.update("INSERT INTO group_application(recruitment_id,actor,status) VALUES (?,?,'APPROVED')", legacyPost, MEMBER);
        check(jdbc.queryForObject("SELECT COUNT(*) FROM group_event_participant WHERE event_id = ?", Integer.class, past) == 1, "unique participant");
        // Linked event remaining capacity is authoritative even if the guest post itself has room.
        jdbc.update("INSERT INTO group_recruitment(title,recruitment_type,starts_at_utc,location_name,capacity) "
                + "VALUES ('future guest','GUEST',UTC_TIMESTAMP(3) + INTERVAL 3 DAY,'court',8)");
        long guestPost = jdbc.queryForObject("SELECT MAX(id) FROM group_recruitment", Long.class);
        jdbc.update("INSERT INTO group_recruitment_owner(recruitment_id,actor) VALUES (?,?)", guestPost, OWNER);
        jdbc.update("INSERT INTO group_club_recruitment(recruitment_id,club_id) VALUES (?,?)", guestPost, id);
        jdbc.update("INSERT INTO group_recruitment_rules(recruitment_id,event_id,deadline_utc,fee) "
                + "VALUES (?,?,UTC_TIMESTAMP(3) + INTERVAL 12 HOUR,0)", guestPost, eventId);
        var recruitmentDao = new RecruitmentDao(jdbc);
        check(recruitmentDao.findById(guestPost).orElseThrow().remaining == 2, "linked remaining");
        check(recruitmentDao.findById(guestPost).orElseThrow().author.equals("스매시"), "post author name");
        // The public list hides started and cancelled posts, but keeps closed upcoming ones.
        check(recruitmentDao.upcoming().stream().map(p -> p.id).collect(java.util.stream.Collectors.toList())
                .equals(java.util.List.of(guestPost)), "past post hidden");
        for (String lifecycle : new String[]{"CANCELLED", "DELETED", "CLOSED", "ACTIVE"}) {
            jdbc.update("UPDATE group_recruitment_rules SET lifecycle=? WHERE recruitment_id=?", lifecycle, guestPost);
            check(recruitmentDao.upcoming().isEmpty() == lifecycle.matches("CANCELLED|DELETED"), "public list " + lifecycle);
        }
        jdbc.update("INSERT INTO group_recruitment(title,recruitment_type,starts_at_utc,location_name,capacity) "
                + "VALUES ('partner','PARTNER',UTC_TIMESTAMP(3) + INTERVAL 3 DAY,'court',1)");
        long partnerPost = jdbc.queryForObject("SELECT MAX(id) FROM group_recruitment", Long.class);
        jdbc.update("INSERT INTO group_recruitment_owner(recruitment_id,actor) VALUES (?,?)", partnerPost, OWNER);
        jdbc.update("INSERT INTO group_application(recruitment_id,actor,status) VALUES (?,?,'APPROVED')", partnerPost, MEMBER);
        check(recruitmentDao.partnerMatches(OWNER).get(0).partner.equals("박회원")
                && recruitmentDao.partnerMatches(MEMBER).get(0).partner.equals("스매시"), "both partners see each other");
        check(new RecruitmentApplicationDao(jdbc).applicants(partnerPost).get(0).name.equals("박회원"), "applicant name");
        jdbc.update("UPDATE group_club_event_rules SET capacity=2 WHERE event_id=?", eventId);
        var full = recruitmentDao.findById(guestPost).orElseThrow();
        check(full.remaining == 0 && !full.canApprove(), "linked event full");
        jdbc.update("INSERT INTO group_saved_recruitment(actor,recruitment_id) VALUES (?,?)", OTHER, guestPost);
        var reminders = new GroupAlertDao(jdbc);
        reminders.addReminders(OTHER);
        check(reminders.inbox(OTHER, null).isEmpty(), "full recruitment no reminder");
        jdbc.update("UPDATE group_club_event_rules SET capacity=4 WHERE event_id=?", eventId);
        reminders.addReminders(OTHER);
        reminders.addReminders(OTHER);
        check(reminders.inbox(OTHER, null).size() == 1, "eligible reminder exactly once");
        // A different actor must never mutate the member's inbox item.
        clubs.removeMember(id, membership, OWNER);
        check(clubs.view(id, MEMBER).membership == ClubCommunity.Membership.CANCELLED, "member removed");
        check(jdbc.queryForObject("SELECT COUNT(*) FROM group_club_attendance WHERE actor=? AND event_id=?", Integer.class, MEMBER, eventId) == 0, "future membership attendance removed");
        check(jdbc.queryForObject("SELECT COUNT(*) FROM group_club_attendance WHERE actor=? AND event_id=?", Integer.class, MEMBER, past) == 1, "historical attendance preserved");
        check(finance.view(id, MEMBER, charge.month).charges.size() == 1, "former member own charge");
        rejected(HttpStatus.FORBIDDEN, () -> finance.view(id, OTHER, charge.month));
        rejected(HttpStatus.FORBIDDEN, () -> board.list(id, MEMBER, null, null));
        var alertDao = new GroupAlertDao(jdbc);
        alertDao.addReminders(MEMBER);
        alertDao.addReminders(MEMBER);
        long alert = alertDao.inbox(MEMBER, null).get(0).id;
        check(!alertDao.read(OTHER, alert) && alertDao.read(MEMBER, alert) && alertDao.read(MEMBER, alert), "alert scope and repeat");

        management(jdbc, clubs, board, finance, tx);
        talk(jdbc, clubs, tx);
        rolesAndWaiting(jdbc, clubs, board, finance, tx);
        System.out.println("PASS: member level, staff duties, event and recruitment waiting");
        System.out.println("PASS: application message, confirmed talk, unread count");
        System.out.println("PASS: notices, owner handover, club closing");
        System.out.println("PASS: phase4 membership removal, historical preservation, finance retries, ledger integrity, alert scope");
        System.out.println("PASS: real DB schedule, repeat, edit, attendance, role visibility, image CRUD, authorization and validation");
    }
}
