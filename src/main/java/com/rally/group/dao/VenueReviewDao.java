package com.rally.group.dao;

import com.rally.group.dto.ActivityLinks.VenueReview;
import com.rally.group.dto.VenueInfo;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** Reads match reviews (venue_review) and club event reviews (group_venue_review) as one list. */
@Repository
public class VenueReviewDao {
    public static final class Row {
        public final VenueReview review = new VenueReview();
        public VenueInfo place;
    }

    private final JdbcTemplate jdbc;

    public VenueReviewDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<Row> find(String actor) {
        // created_at of a match review is a TIMESTAMP, so read it as an instant that ignores the session time zone.
        return jdbc.query("SELECT v.*, " + MemberNames.name("m") + " AS author_name FROM ("
                        + "SELECT NULL AS review_id, 'MATCH' AS source, CONCAT('user:', CONVERT(r.member_id USING utf8mb4)) COLLATE utf8mb4_bin AS actor, "
                        + "r.rating, r.content, UNIX_TIMESTAMP(r.created_at) * 1000 AS created_ms, NULL AS venue_info, "
                        + "r.location_name AS name, r.location_address AS address, e.latitude, e.longitude "
                        + "FROM venue_review r JOIN match_entry e ON e.id = r.match_id "
                        + "WHERE r.id NOT IN (" + ActivityLinkDao.REPEATED_REVIEWS + ") "
                        + "UNION ALL SELECT r.id, 'EVENT', r.actor, r.rating, r.content, "
                        + "TIMESTAMPDIFF(MICROSECOND, '1970-01-01', r.created_at) DIV 1000, e.venue_info, e.venue, NULL, NULL, NULL "
                        + "FROM group_venue_review r JOIN group_club_event e ON e.id = r.event_id) v"
                        + MemberNames.join("m", "v.actor") + "ORDER BY v.created_ms DESC",
                (row, index) -> {
                    Row found = new Row();
                    found.review.source = VenueReview.Source.valueOf(row.getString("source"));
                    found.review.author = row.getString("author_name");
                    found.review.rating = row.getInt("rating");
                    found.review.content = row.getString("content");
                    found.review.createdAt = java.time.Instant.ofEpochMilli(row.getLong("created_ms")).toString();
                    found.review.mine = row.getString("actor").equals(actor);
                    if (found.review.mine) found.review.id = row.getObject("review_id", Long.class);
                    String snapshot = row.getString("venue_info");
                    if (snapshot != null) {
                        found.place = VenueInfoStorage.read(snapshot);
                    } else {
                        found.place = new VenueInfo();
                        found.place.name = row.getString("name");
                        found.place.address = row.getString("address");
                        found.place.latitude = row.getObject("latitude", Double.class);
                        found.place.longitude = row.getObject("longitude", Double.class);
                    }
                    return found;
                });
    }
}
