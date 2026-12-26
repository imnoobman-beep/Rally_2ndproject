package com.rally.match.dao;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;
import java.util.function.BooleanSupplier;

import javax.sql.DataSource;

import org.springframework.stereotype.Repository;

import com.rally.match.dto.MatchDto;
import com.rally.match.dto.MatchJournalDto;
import com.rally.match.dto.MatchScoreDto;
import com.rally.match.dto.VenueReviewDto;

@Repository
public class MatchDao {

    private final DataSource dataSource;

    public MatchDao(DataSource dataSource) {
        this.dataSource = dataSource;
    }

    private Connection getConnection() throws SQLException {
        return dataSource.getConnection();
    }

    public List<MatchDto> findAll(String memberId) {
        List<MatchDto> list = new ArrayList<>();
        String sql = "SELECT m.*, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id) AS participant_count, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id AND mp.member_id = ?) AS is_joined, "
                + "(SELECT COUNT(*) FROM venue_review vr WHERE vr.match_id = m.id AND vr.member_id = ?) AS is_reviewed, "
                + "(SELECT COUNT(*) FROM match_journal mj WHERE mj.match_id = m.id AND mj.member_id = ? AND mj.kind = 'ACTIVITY') AS is_activity_written, "
                + "(SELECT COUNT(*) FROM match_journal mj WHERE mj.match_id = m.id AND mj.member_id = ? AND mj.kind = 'SELF') AS is_self_reviewed "
                + "FROM match_entry m ORDER BY m.match_date DESC, m.id DESC";

        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setString(1, memberId);
            for (int i = 2; i <= 4; i++) ps.setString(i, memberId);
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    list.add(mapRow(rs));
                }
            }
        } catch (Exception e) {
            // 빈 목록으로 숨기면 '경기 없음'처럼 보이므로 오류로 알립니다.
            throw new IllegalStateException("경기 목록 조회 실패 (match-score-journal.sql 적용 여부 확인)", e);
        }
        return list;
    }

    public MatchDto findById(Long id, String memberId) {
        String sql = "SELECT m.*, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id) AS participant_count, "
                + "(SELECT COUNT(*) FROM match_participant mp WHERE mp.match_id = m.id AND mp.member_id = ?) AS is_joined, "
                + "(SELECT COUNT(*) FROM venue_review vr WHERE vr.match_id = m.id AND vr.member_id = ?) AS is_reviewed, "
                + "(SELECT COUNT(*) FROM match_journal mj WHERE mj.match_id = m.id AND mj.member_id = ? AND mj.kind = 'ACTIVITY') AS is_activity_written, "
                + "(SELECT COUNT(*) FROM match_journal mj WHERE mj.match_id = m.id AND mj.member_id = ? AND mj.kind = 'SELF') AS is_self_reviewed "
                + "FROM match_entry m WHERE m.id = ?";

        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setString(1, memberId);
            for (int i = 2; i <= 4; i++) ps.setString(i, memberId);
            ps.setLong(5, id);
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

    /** 화면을 연 뒤 다른 참여자가 먼저 저장했다면 아무것도 바꾸지 않고 false를 돌려줍니다. */
    public boolean updateScore(Long id, MatchScoreDto score) {
        String sql = "UPDATE match_entry SET my_score = ?, opponent_score = ?, set_scores = ?, "
                + "score_version = score_version + 1, status = IF(?, 'COMPLETED', status) "
                + "WHERE id = ? AND score_version = ?";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setInt(1, score.getMyScore());
            ps.setInt(2, score.getOpponentScore());
            ps.setString(3, score.getSetScores());
            ps.setBoolean(4, score.isFinish());
            ps.setLong(5, id);
            ps.setInt(6, score.getVersion());
            return ps.executeUpdate() == 1;
        } catch (SQLException e) {
            throw new IllegalStateException("Failed to save score", e);
        }
    }

    public void saveJournal(Long matchId, String memberId, String kind, Integer rating, String content) {
        String sql = "INSERT INTO match_journal (match_id, member_id, kind, rating, content) VALUES (?, ?, ?, ?, ?) "
                + "ON DUPLICATE KEY UPDATE rating = VALUES(rating), content = VALUES(content)";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, matchId);
            ps.setString(2, memberId);
            ps.setString(3, kind);
            ps.setObject(4, rating, Types.INTEGER);
            ps.setString(5, content);
            ps.executeUpdate();
        } catch (SQLException e) {
            throw new IllegalStateException("Failed to save match journal", e);
        }
    }

    /** 한 경기의 모든 참여자가 쓴 활동 기록. */
    public List<MatchJournalDto> findActivities(Long matchId, String viewerId) {
        return findJournals("mj.match_id = ? AND mj.kind = 'ACTIVITY'", matchId, viewerId);
    }

    /** 본인이 쓴 자기 리뷰 전체. */
    public List<MatchJournalDto> findSelfReviews(String memberId) {
        return findJournals("mj.member_id = ? AND mj.kind = 'SELF'", memberId, memberId);
    }

    private List<MatchJournalDto> findJournals(String where, Object key, String viewerId) {
        String sql = "SELECT mj.*, COALESCE(NULLIF(m.nickname, ''), m.name, '랠리 회원') AS author_name "
                + "FROM match_journal mj LEFT JOIN member m ON mj.member_id = m.id WHERE " + where
                + " ORDER BY mj.created_at, mj.id";
        List<MatchJournalDto> list = new ArrayList<>();
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setObject(1, key);
            try (ResultSet rs = ps.executeQuery()) {
                while (rs.next()) {
                    MatchJournalDto dto = new MatchJournalDto();
                    dto.setMatchId(rs.getLong("match_id"));
                    dto.setAuthorName(rs.getString("author_name"));
                    dto.setMine(viewerId.equalsIgnoreCase(rs.getString("member_id")));
                    int rating = rs.getInt("rating");
                    dto.setRating(rs.wasNull() ? null : rating);
                    dto.setContent(rs.getString("content"));
                    Timestamp ts = rs.getTimestamp("updated_at");
                    dto.setUpdatedAt(ts != null ? ts.toString().substring(0, 16) : "");
                    list.add(dto);
                }
            }
        } catch (SQLException e) {
            throw new IllegalStateException("Failed to read match journal", e);
        }
        return list;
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

    /** 점수, 활동 기록, 자기 리뷰, 구장 리뷰 중 하나라도 남은 경기인지 확인합니다. */
    public boolean hasRecords(Long id) {
        String sql = "SELECT EXISTS (SELECT 1 FROM match_entry WHERE id = ? AND score_version > 0) "
                + "OR EXISTS (SELECT 1 FROM match_journal WHERE match_id = ?) "
                + "OR EXISTS (SELECT 1 FROM venue_review WHERE match_id = ?)";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            for (int i = 1; i <= 3; i++) ps.setLong(i, id);
            try (ResultSet rs = ps.executeQuery()) {
                return rs.next() && rs.getBoolean(1);
            }
        } catch (SQLException e) {
            throw new IllegalStateException("Failed to read match records", e);
        }
    }

    /** 확인한 뒤 점수가 저장되었다면 삭제하지 않고 false를 돌려줍니다. */
    public boolean delete(Long id, int scoreVersion) {
        String sql = "DELETE FROM match_entry WHERE id = ? AND score_version = ?";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, id);
            ps.setInt(2, scoreVersion);
            return ps.executeUpdate() == 1;
        } catch (Exception e) {
            throw new IllegalStateException("Failed to delete match", e);
        }
    }

    /** 경기를 잠근 채 확인해 동시에 신청해도 정원을 넘지 않습니다. 정원이 찼거나 [closed]이면 false. */
    public boolean joinMatch(Long matchId, String memberId, int capacity, BooleanSupplier closed) {
        String lock = "SELECT id FROM match_entry WHERE id = ? FOR UPDATE";
        String count = "SELECT COUNT(*) FROM match_participant WHERE match_id = ? AND member_id <> ?";
        try (Connection conn = getConnection()) {
            conn.setAutoCommit(false);
            try (PreparedStatement ps = conn.prepareStatement(lock);
                 PreparedStatement others = conn.prepareStatement(count)) {
                ps.setLong(1, matchId);
                ps.executeQuery().close();
                others.setLong(1, matchId);
                others.setString(2, memberId);
                boolean open;
                try (ResultSet rs = others.executeQuery()) {
                    open = rs.next() && rs.getInt(1) < capacity && !closed.getAsBoolean();
                }
                if (open) insertParticipant(conn, matchId, memberId);
                conn.commit();
                return open;
            } catch (SQLException | RuntimeException e) {
                conn.rollback();
                throw e;
            }
        } catch (SQLException e) {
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

    /** 점수가 저장된 경기의 참가자는 바꾸지 않고 false를 돌려줍니다. */
    public boolean cancelJoin(Long matchId, String memberId) {
        String sql = "DELETE p FROM match_participant p JOIN match_entry m ON m.id = p.match_id "
                + "WHERE p.match_id = ? AND p.member_id = ? AND m.score_version = 0";
        try (Connection conn = getConnection();
             PreparedStatement ps = conn.prepareStatement(sql)) {
            ps.setLong(1, matchId);
            ps.setString(2, memberId);
            return ps.executeUpdate() == 1;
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
        dto.setSetScores(rs.getString("set_scores"));
        dto.setScoreVersion(rs.getInt("score_version"));
        dto.setActivityWritten(rs.getInt("is_activity_written") > 0);
        dto.setSelfReviewed(rs.getInt("is_self_reviewed") > 0);
        return dto;
    }
}