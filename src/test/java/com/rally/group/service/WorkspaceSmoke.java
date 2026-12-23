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
        System.out.println("PASS: real DB schedule, repeat, edit, attendance, role visibility, image CRUD, authorization and validation");
    }
}
