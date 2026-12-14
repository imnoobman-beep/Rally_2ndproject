package com.rally.match.dao;

import java.sql.*;
import java.util.ArrayList;
import java.util.List;
import org.springframework.stereotype.Repository;
import com.rally.match.dto.MatchDto;

@Repository
public class MatchDao {

    private Connection getConnection() throws Exception {
        Class.forName("com.mysql.cj.jdbc.Driver");
        String url = "jdbc:mysql://localhost:3306/rally?serverTimezone=Asia/Seoul&characterEncoding=UTF-8";
        String user = System.getenv("RALLY_DB_USER");
        String password = System.getenv("RALLY_DB_PASSWORD");
        return DriverManager.getConnection(url, user, password);
    }

    // 1. 경기 목록 조회
    public List<MatchDto> findAll() {
        List<MatchDto> list = new ArrayList<>();
        String sql = "SELECT * FROM match_entry ORDER BY id DESC";

        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql);
             ResultSet rs = pstmt.executeQuery()) {

            while (rs.next()) {
                MatchDto dto = new MatchDto();
                dto.setId(rs.getLong("id"));
                dto.setTitle(rs.getString("title"));
                dto.setMatchDate(rs.getString("match_date"));
                dto.setMatchType(rs.getString("match_type"));
                dto.setLocationName(rs.getString("location_name"));
                dto.setLocationAddress(rs.getString("location_address"));
                dto.setLatitude(rs.getDouble("latitude"));
                dto.setLongitude(rs.getDouble("longitude"));
                dto.setStatus(rs.getString("status"));
                dto.setMyScore(rs.getInt("my_score"));
                dto.setOpponentScore(rs.getInt("opponent_score"));
                list.add(dto);
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return list;
    }

    // 2. 새 경기 등록
    public int insert(MatchDto dto) {
        String sql = "INSERT INTO match_entry "
                   + "(title, match_date, match_type, location_name, location_address, latitude, longitude, status) "
                   + "VALUES (?, ?, ?, ?, ?, ?, ?, 'SCHEDULED')";

        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {

            pstmt.setString(1, dto.getTitle());
            pstmt.setString(2, dto.getMatchDate());
            pstmt.setString(3, dto.getMatchType());
            pstmt.setString(4, dto.getLocationName());
            pstmt.setString(5, dto.getLocationAddress());
            pstmt.setObject(6, dto.getLatitude());
            pstmt.setObject(7, dto.getLongitude());
            return pstmt.executeUpdate();
        } catch (Exception e) {
            e.printStackTrace();
            return 0;
        }
    }

    // 2-1. 예정된 경기 정보 수정
    public int update(MatchDto dto) {
        String sql = "UPDATE match_entry SET "
                   + "title = ?, match_date = ?, match_type = ?, "
                   + "location_name = ?, location_address = ?, latitude = ?, longitude = ? "
                   + "WHERE id = ?";

        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {

            pstmt.setString(1, dto.getTitle());
            pstmt.setString(2, dto.getMatchDate());
            pstmt.setString(3, dto.getMatchType());
            pstmt.setString(4, dto.getLocationName());
            pstmt.setString(5, dto.getLocationAddress());
            pstmt.setObject(6, dto.getLatitude());
            pstmt.setObject(7, dto.getLongitude());
            pstmt.setLong(8, dto.getId());
            return pstmt.executeUpdate();
        } catch (Exception e) {
            e.printStackTrace();
            return 0;
        }
    }

    // 3. 경기 결과(스코어) 입력 및 완료 처리
    public int updateResult(Long id, int myScore, int opponentScore) {
        String sql = "UPDATE match_entry SET my_score = ?, opponent_score = ?, status = 'COMPLETED' WHERE id = ?";

        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {

            pstmt.setInt(1, myScore);
            pstmt.setInt(2, opponentScore);
            pstmt.setLong(3, id);
            return pstmt.executeUpdate();
        } catch (Exception e) {
            e.printStackTrace();
            return 0;
        }
    }

    // 4. 경기 삭제
    public int delete(Long id) {
        String sql = "DELETE FROM match_entry WHERE id = ?";

        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {

            pstmt.setLong(1, id);
            return pstmt.executeUpdate();
        } catch (Exception e) {
            e.printStackTrace();
            return 0;
        }
    }
}