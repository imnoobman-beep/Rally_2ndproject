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
        var posts = new RecruitmentService(recruitmentDao, applications, new ClubCommunityDao(jdbc), clubs, new GroupAlertDao(jdbc), tx);
        var applying = new RecruitmentApplicationService(posts, applications, clubs, new ClubCommunityDao(jdbc), new GroupAlertDao(jdbc));
        String soon = Instant.now().plus(5, ChronoUnit.DAYS).toString();
        var memberPost = new com.rally.group.dto.RecruitmentDto.CreateRequest();
        memberPost.title = "join us"; memberPost.type = com.rally.group.dto.RecruitmentDto.Type.MEMBER;
        memberPost.capacity = 5; memberPost.location = "court"; memberPost.startsAt = soon; memberPost.clubId = id;
        long joinPost = posts.create(memberPost, chief).id;
        applying.apply(joinPost, next);
        applying.decide(joinPost, clubs.view(id, chief).requests.get(0).id, chief, com.rally.group.dto.RecruitmentActivity.Status.APPROVED);
        clubs.join(id, twin);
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
        applying.apply(guestId, guest);
        clubs.join(id, waiting);
        clubs.addNotice(id, chief, "kept notice", "body");
        var write = new ClubBoard.Input(); write.category = ClubBoard.Category.GENERAL; write.title = "kept"; write.body = "text";
        long postId = board.save(id, null, twin, write).post.id;
        var charge = new com.rally.group.dto.ClubFinance.ChargeInput();
        var today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Seoul"));
        charge.month = java.time.YearMonth.from(today).toString(); charge.dueOn = today.plusDays(5).toString(); charge.amount = 1000;
        finance.issue(id, chief, charge);
        jdbc.update("INSERT INTO group_saved_club(actor,club_id) VALUES (?,?)", guest, id);
        jdbc.update("INSERT INTO group_proximity_lease(token,club_id,actor,issued_at_ms,expires_at_ms) VALUES ('aaaaaaaaaaaaaaaa',?,?,1,?)",
                id, twin, System.currentTimeMillis() + 600000);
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
        check(jdbc.queryForObject("SELECT COUNT(*) FROM group_proximity_lease WHERE club_id=? AND stopped_at_ms IS NULL", Integer.class, id) == 0, "proximity stopped");
        check(clubs.view(id, twin).notices.size() == 1 && board.detail(id, postId, twin).post.title.equals("kept"), "records readable");
        long line = finance.view(id, twin, charge.month).charges.get(0).id;
        finance.markPaid(id, line, chief, true);
        check(finance.view(id, twin, charge.month).charges.get(0).paidAt != null, "settlement after closing");
        rejected(HttpStatus.CONFLICT, () -> clubs.close(id, chief));
        rejected(HttpStatus.CONFLICT, () -> clubs.join(id, waiting));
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
                new RecruitmentDao(jdbc), new RecruitmentApplicationDao(jdbc), new GroupAlertDao(jdbc), tx);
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
        clubs.join(id, OTHER);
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
        System.out.println("PASS: notices, owner handover, club closing");
        System.out.println("PASS: phase4 membership removal, historical preservation, finance retries, ledger integrity, alert scope");
        System.out.println("PASS: real DB schedule, repeat, edit, attendance, role visibility, image CRUD, authorization and validation");
    }
}
