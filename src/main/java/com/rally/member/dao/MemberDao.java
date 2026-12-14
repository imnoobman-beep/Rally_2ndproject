package com.rally.member.dao;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.util.ArrayList;
import java.util.List;
import com.rally.member.dto.MemberDto;

public class MemberDao {

    private Connection getConnection() throws Exception {
        Class.forName("com.mysql.cj.jdbc.Driver");
        String url = "jdbc:mysql://localhost:3306/rally?serverTimezone=Asia/Seoul&characterEncoding=UTF-8";
        String user = System.getenv("RALLY_DB_USER") != null ? System.getenv("RALLY_DB_USER") : "root";
        String pass = System.getenv("RALLY_DB_PASSWORD") != null ? System.getenv("RALLY_DB_PASSWORD") : "1234";
        return DriverManager.getConnection(url, user, pass);
    }

    private MemberDto toDto(ResultSet rs) throws Exception {
        MemberDto dto = new MemberDto();
        dto.setId(rs.getString("id"));
        dto.setPw(""); // 보안상 응답에는 비밀번호 제외
        dto.setName(rs.getString("name"));
        dto.setEmail(rs.getString("email"));
        dto.setRole(rs.getString("role"));
        dto.setPatternCode(rs.getString("pattern_code"));
        dto.setProvider(rs.getString("provider"));
        dto.setJoinDate(rs.getString("join_date"));
        return dto;
    }

    // 1. 일반 로그인 (ID + PW)
    public MemberDto login(String id, String pw) {
        String sql = "SELECT * FROM member WHERE id = ? AND pw = ?";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, id);
            pstmt.setString(2, pw);
            try (ResultSet rs = pstmt.executeQuery()) {
                if (rs.next()) return toDto(rs);
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return null;
    }

    // 2. 패턴 로그인 (ID + pattern_code)
    public MemberDto loginByPattern(String id, String patternCode) {
        if (patternCode == null || patternCode.trim().isEmpty()) return null;
        String sql = "SELECT * FROM member WHERE id = ? AND pattern_code = ?";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, id);
            pstmt.setString(2, patternCode.trim());
            try (ResultSet rs = pstmt.executeQuery()) {
                if (rs.next()) return toDto(rs);
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return null;
    }

    // 3. 회원가입
    public boolean joinMember(MemberDto dto) {
        String sql = "INSERT INTO member (id, pw, name, email, role, pattern_code, provider) VALUES (?, ?, ?, ?, 'USER', ?, 'LOCAL')";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, dto.getId());
            pstmt.setString(2, dto.getPw());
            pstmt.setString(3, dto.getName());
            pstmt.setString(4, dto.getEmail() != null ? dto.getEmail() : "");
            pstmt.setString(5, dto.getPatternCode() != null ? dto.getPatternCode() : "");
            return pstmt.executeUpdate() > 0;
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }

    // 4. 패턴 등록 / 변경
    public boolean updatePattern(String id, String patternCode) {
        String sql = "UPDATE member SET pattern_code = ? WHERE id = ?";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, patternCode);
            pstmt.setString(2, id);
            return pstmt.executeUpdate() > 0;
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }

    // 5. 관리자: 전체 회원 목록
    public List<MemberDto> getMemberList() {
        List<MemberDto> list = new ArrayList<>();
        String sql = "SELECT * FROM member ORDER BY join_date DESC";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql);
             ResultSet rs = pstmt.executeQuery()) {
            while (rs.next()) {
                list.add(toDto(rs));
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return list;
    }

    // 6. 관리자: 회원 권한 변경 (USER <-> ADMIN)
    public boolean updateRole(String id, String role) {
        String sql = "UPDATE member SET role = ? WHERE id = ?";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, role);
            pstmt.setString(2, id);
            return pstmt.executeUpdate() > 0;
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }

    // 7. 관리자: 회원 삭제
    public boolean deleteMember(String id) {
        String sql = "DELETE FROM member WHERE id = ?";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, id);
            return pstmt.executeUpdate() > 0;
        } catch (Exception e) {
            e.printStackTrace();
            return false;
        }
    }

    // 8. 아이디로 회원 단건 조회
    public MemberDto findById(String id) {
        String sql = "SELECT * FROM member WHERE id = ?";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, id);
            try (ResultSet rs = pstmt.executeQuery()) {
                if (rs.next()) return toDto(rs);
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        return null;
    }

    // 9. 소셜 회원 조회 / 자동 회원가입
    public MemberDto findOrCreateSocialMember(String id, String name, String provider) {
        MemberDto existing = findById(id);
        if (existing != null) {
            return existing;
        }
        String sql = "INSERT INTO member (id, pw, name, email, role, pattern_code, provider) "
                   + "VALUES (?, 'SOCIAL', ?, '', 'USER', '', ?)";
        try (Connection conn = getConnection();
             PreparedStatement pstmt = conn.prepareStatement(sql)) {
            pstmt.setString(1, id);
            pstmt.setString(2, name);
            pstmt.setString(3, provider);
            pstmt.executeUpdate();
            return findById(id);
        } catch (Exception e) {
            e.printStackTrace();
            return null;
        }
    }
}