package com.rally.group.dao;

import com.rally.group.dto.ClubBoard.*;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class ClubBoardDao {
    private final JdbcTemplate jdbc;

    public ClubBoardDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    private RowMapper<Entry> postMapper(String actor, boolean owner, boolean detail) {
        return (row, index) -> {
            String author = row.getString("actor");
            LocalDateTime edited = row.getObject("edited_at", LocalDateTime.class);
            Entry entry = new Entry(row.getLong("id"), Category.valueOf(row.getString("category")),
                    row.getString("title"), row.getString("body"), row.getString("member_name"),
                    row.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                    edited == null ? null : edited.toInstant(ZoneOffset.UTC).toString(),
                    actor.equals(author), owner || actor.equals(author));
            entry.hasImage = row.getBoolean("has_image");
            if (detail && entry.hasImage) {
                entry.imageBase64 = java.util.Base64.getEncoder().encodeToString(row.getBytes("image_data"));
            }
            return entry;
        };
    }

    // Never fetch large image bytes for lists or home previews.
    private static final String POST_COLUMNS = "p.id, p.club_id, p.actor, p.category, p.title, p.body, p.created_at, p.edited_at, "
            + "(p.image_data IS NOT NULL) AS has_image, " + MemberNames.name("m") + " AS member_name";
    private static final String POSTS = " FROM group_club_post p" + MemberNames.join("m", "p.actor");

    public List<Entry> list(long clubId, String actor, boolean owner, Category category, Long before) {
        String code = category == null ? null : category.name();
        return jdbc.query("SELECT " + POST_COLUMNS + POSTS + "WHERE p.club_id = ? AND (? IS NULL OR p.category = ?) "
                + "AND (? IS NULL OR p.id < ?) ORDER BY p.id DESC LIMIT 30", postMapper(actor, owner, false),
                clubId, code, code, before, before);
    }

    public Optional<Entry> find(long clubId, long postId, String actor, boolean owner) {
        return jdbc.query("SELECT " + POST_COLUMNS + ", p.image_data" + POSTS + "WHERE p.club_id = ? AND p.id = ?",
                postMapper(actor, owner, true), clubId, postId).stream().findFirst();
    }

    public long create(long clubId, String actor, Input input, byte[] image) {
        GeneratedKeyHolder keys = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO group_club_post (club_id, actor, category, title, body, image_data, created_at) "
                    + "VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP(3))", Statement.RETURN_GENERATED_KEYS);
            statement.setLong(1, clubId);
            statement.setString(2, actor);
            statement.setString(3, input.category.name());
            statement.setString(4, input.title);
            statement.setString(5, input.body);
            statement.setBytes(6, image);
            return statement;
        }, keys);
        return keys.getKey().longValue();
    }

    public void edit(long clubId, long postId, Input input, byte[] image) {
        if (input.imageProvided()) {
            jdbc.update("UPDATE group_club_post SET category = ?, title = ?, body = ?, image_data = ?, edited_at = UTC_TIMESTAMP(3) "
                    + "WHERE club_id = ? AND id = ?", input.category.name(), input.title, input.body, image, clubId, postId);
        } else {
            jdbc.update("UPDATE group_club_post SET category = ?, title = ?, body = ?, edited_at = UTC_TIMESTAMP(3) "
                    + "WHERE club_id = ? AND id = ?", input.category.name(), input.title, input.body, clubId, postId);
        }
    }

    public void delete(long clubId, long postId) {
        jdbc.update("DELETE FROM group_club_post WHERE club_id = ? AND id = ?", clubId, postId);
    }

    public List<Comment> comments(long postId, String actor, boolean owner) {
        return jdbc.query("SELECT c.*, " + MemberNames.name("m") + " AS member_name FROM group_club_comment c"
                + MemberNames.join("m", "c.actor") + "WHERE c.post_id = ? ORDER BY c.id", (row, index) -> {
            String author = row.getString("actor");
            return new Comment(row.getLong("id"), row.getString("body"), row.getString("member_name"),
                    row.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC).toString(),
                    owner || actor.equals(author));
        }, postId);
    }

    public void comment(long postId, String actor, String body) {
        jdbc.update("INSERT INTO group_club_comment (post_id, actor, body, created_at) "
                + "VALUES (?, ?, ?, UTC_TIMESTAMP(3))", postId, actor, body);
    }

    public boolean deleteComment(long postId, long commentId, String actor, boolean owner) {
        return jdbc.update("DELETE FROM group_club_comment WHERE post_id = ? AND id = ? AND (? OR actor = ?)",
                postId, commentId, owner, actor) == 1;
    }
}
