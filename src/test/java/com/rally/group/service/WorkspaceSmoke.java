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

        System.out.println("PASS: phase4 membership removal, historical preservation, finance retries, ledger integrity, alert scope");
        System.out.println("PASS: real DB schedule, repeat, edit, attendance, role visibility, image CRUD, authorization and validation");
    }
}
