package com.rally.match.dao;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import org.springframework.stereotype.Repository;

import com.rally.match.dto.MatchDto;
import com.rally.match.dto.VenueReviewDto;

@Repository
public class MatchDao {

    private static final String DB_URL = "jdbc:mysql://localhost:3306/rally?serverTimezone=Asia/Seoul&characterEncoding=UTF-8";
    private static final String DB_USER = System.getenv("RALLY_DB_USER") != null ? System.getenv("RALLY_DB_USER") : "root";
    private static final String DB_PASS = System.getenv("RALLY_DB_PASSWORD") != null ? System.getenv("RALLY_DB_PASSWORD") : "root";

    private Connection getConnection() throws Exception {
        Class.forName("com.mysql.cj.jdbc.Driver");
        return DriverManager.getConnection(DB_URL, DB_USER, DB_PASS);
    }

    public List<MatchDto> findAll(String memberId) {
        List<MatchDto> list = new ArrayList<>();
        String sql = "SELECT m.*, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id) AS participant_count, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id AND mp.member_id = ?) AS is_joined, "
                + "(SELECT COUNT(*) FROM venue_review vr WHERE vr.match_id = m.id AND vr.member_id = ?) AS is_reviewed "
                + "FROM match_entry m ORDER BY m.match_date DESC, m.id DESC";

        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setString(1, memberId);
            ps.setString(2, memberId);
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    list.add(mapRow(rs));
                }
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return list;
    }

    public MatchDto findById(Long id, String memberId) {
        String sql = "SELECT m.*, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id) AS participant_count, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id AND mp.member_id = ?) AS is_joined, "
                + "(SELECT COUNT(*) FROM venue_review vr WHERE vr.match_id = m.id AND vr.member_id = ?) AS is_reviewed "
                + "FROM match_entry m WHERE m.id = ?";

        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setString(1, memberId);
            ps.setString(2, memberId);
            ps.setLong(3, id);
            try (ResultSet rs = ps.executeQuery()) {
                if (rs.next()) {
                    return mapRow(rs);
                }
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return null;
    }

    public long insert(MatchDto dto) {
        String sql = "INSERT INTO match_entry "
                + "(title, match_date, end_time, match_type, location_name, location_address, venue_type, latitude, longitude, status, host_id) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'SCHEDULED', ?)";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS)) {
            ps.setString(1, dto.getTitle());
            ps.setString(2, dto.getMatchDate());
            ps.setString(3, dto.getEndTime() != null ? dto.getEndTime() : "");
            ps.setString(4, dto.getMatchType());
            ps.setString(5, dto.getLocationName());
            ps.setString(6, dto.getLocationAddress());
            ps.setString(7, dto.getVenueType() != null && !dto.getVenueType().isEmpty() ? dto.getVenueType() : "체육관");
            if (dto.getLatitude() != null) ps.setDouble(8, dto.getLatitude()); else ps.setNull(8, Types.DOUBLE);
            if (dto.getLongitude() != null) ps.setDouble(9, dto.getLongitude()); else ps.setNull(9, Types.DOUBLE);
            String host = (dto.getHostId() != null && !dto.getHostId().isEmpty()) ? dto.getHostId() : "test";
            ps.setString(10, host);
            conn.setAutoCommit(false);
            try {
                ps.executeUpdate();
                long newId;
                try (ResultSet keys = ps.getGeneratedKeys()) {
                    if (!keys.next()) {
                        throw new SQLException("Match insert returned no ID");
                    }
                    newId = keys.getLong(1);
                }
                insertParticipant(conn, newId, host);
                conn.commit();
                return newId;
            } catch (SQLException e) {
                conn.rollback();
                throw e;
            }
        } catch (Exception e) {
            throw new IllegalStateException("Failed to register match", e);
        }
    }

    public void updateResult(Long id, int myScore, int opponentScore) {
        String sql = "UPDATE match_entry SET status = 'COMPLETED', my_score = ?, opponent_score = ? WHERE id = ?";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setInt(1, myScore);
            ps.setInt(2, opponentScore);
            ps.setLong(3, id);
            ps.executeUpdate();
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    public void markCompleted(Long id) {
        String sql = "UPDATE match_entry SET status = 'COMPLETED' WHERE id = ? AND status = 'SCHEDULED'";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, id);
            ps.executeUpdate();
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    public void delete(Long id) {
        String sql = "DELETE FROM match_entry WHERE id = ?";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, id);
            ps.executeUpdate();
        } catch (Exception e) {
            throw new IllegalStateException("Failed to delete match", e);
        }
    }

    public void joinMatch(Long matchId, String memberId) {
        try (Connection conn = getConnection()) {
            insertParticipant(conn, matchId, memberId);
        } catch (Exception e) {
            throw new IllegalStateException("Failed to join match", e);
        }
    }

    private void insertParticipant(Connection conn, long matchId, String memberId) throws SQLException {
        String sql = "INSERT INTO match_participant (match_id, member_id, status) VALUES (?, ?, 'JOINED') "
                + "ON DUPLICATE KEY UPDATE status = 'JOINED'";
        try (PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, matchId);
            ps.setString(2, memberId);
            ps.executeUpdate();
        }
    }

    public void cancelJoin(Long matchId, String memberId) {
        String sql = "DELETE FROM match_participant WHERE match_id = ? AND member_id = ?";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, matchId);
            ps.setString(2, memberId);
            ps.executeUpdate();
        } catch (Exception e) {
            throw new IllegalStateException("Failed to cancel participation", e);
        }
    }

    public boolean insertReview(VenueReviewDto review) {
        String sql = "INSERT INTO venue_review (match_id, member_id, location_name, location_address, venue_type, rating, content) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?) "
                + "ON DUPLICATE KEY UPDATE rating = VALUES(rating), content = VALUES(content)";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, review.getMatchId());
            ps.setString(2, review.getMemberId());
            ps.setString(3, review.getLocationName());
            ps.setString(4, review.getLocationAddress() != null ? review.getLocationAddress() : "");
            ps.setString(5, review.getVenueType() != null ? review.getVenueType() : "체육관");
            ps.setInt(6, review.getRating());
            ps.setString(7, review.getContent());
            return ps.executeUpdate() > 0;
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }

    public List<VenueReviewDto> findReviews(String venueType, String keyword) {
        List<VenueReviewDto> list = new ArrayList<>();
        StringBuilder sql = new StringBuilder(
                "SELECT vr.*, COALESCE(NULLIF(m.nickname, ''), m.name, vr.member_id) AS author_name "
                + "FROM venue_review vr LEFT JOIN member m ON vr.member_id = m.id WHERE 1=1 ");
        List<Object> params = new ArrayList<>();

        if (venueType != null && !venueType.isEmpty() && !"전체".equals(venueType)) {
            sql.append("AND vr.venue_type = ? ");
            params.add(venueType);
        }
        if (keyword != null && !keyword.trim().isEmpty()) {
            sql.append("AND (vr.location_name LIKE ? OR vr.location_address LIKE ?) ");
            String like = "%" + keyword.trim() + "%";
            params.add(like);
            params.add(like);
        }
        sql.append("ORDER BY vr.created_at DESC, vr.id DESC");

        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql.toString())) {
            for (int i = 0; i < params.size(); i++) {
                ps.setObject(i + 1, params.get(i));
            }
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    VenueReviewDto dto = new VenueReviewDto();
                    dto.setId(rs.getLong("id"));
                    dto.setMatchId(rs.getLong("match_id"));
                    dto.setMemberId(rs.getString("member_id"));
                    dto.setAuthorName(rs.getString("author_name"));
                    dto.setLocationName(rs.getString("location_name"));
                    dto.setLocationAddress(rs.getString("location_address"));
                    dto.setVenueType(rs.getString("venue_type"));
                    dto.setRating(rs.getInt("rating"));
                    dto.setContent(rs.getString("content"));
                    Timestamp ts = rs.getTimestamp("created_at");
                    dto.setCreatedAt(ts != null ? ts.toString().substring(0, 16) : "");
                    list.add(dto);
                }
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return list;
    }

    private MatchDto mapRow(ResultSet rs) throws SQLException {
        MatchDto dto = new MatchDto();
        dto.setId(rs.getLong("id"));
        dto.setTitle(rs.getString("title"));
        dto.setMatchDate(rs.getString("match_date"));
        dto.setEndTime(rs.getString("end_time"));
        dto.setMatchType(rs.getString("match_type"));
        dto.setLocationName(rs.getString("location_name"));
        dto.setLocationAddress(rs.getString("location_address"));
        dto.setVenueType(rs.getString("venue_type"));
        double lat = rs.getDouble("latitude");
        dto.setLatitude(rs.wasNull() ? null : lat);
        double lng = rs.getDouble("longitude");
        dto.setLongitude(rs.wasNull() ? null : lng);
        dto.setStatus(rs.getString("status"));
        dto.setMyScore(rs.getInt("my_score"));
        dto.setOpponentScore(rs.getInt("opponent_score"));
        dto.setHostId(rs.getString("host_id"));
        dto.setParticipantCount(rs.getInt("participant_count"));
        dto.setJoined(rs.getInt("is_joined") > 0);
        dto.setReviewed(rs.getInt("is_reviewed") > 0);
        return dto;
    }
}