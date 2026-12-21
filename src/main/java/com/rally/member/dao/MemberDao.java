package com.rally.member.dao;

import java.util.List;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.EmptyResultDataAccessException;
import org.springframework.jdbc.core.BeanPropertyRowMapper;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import com.rally.member.dto.MemberDto;

@Repository
public class MemberDao {

    @Autowired
    private JdbcTemplate template;

    // 1. 일반 로그인 (ID + PW)
    public MemberDto login(String id, String pw) {
        String sql = "SELECT id, nickname, name, email, address, birth_date, interests, intro, role, provider, join_date FROM member WHERE id = ? AND pw = ? AND provider = 'LOCAL'";
        try {
            return template.queryForObject(sql, new BeanPropertyRowMapper<>(MemberDto.class), id, pw);
        } catch (EmptyResultDataAccessException e) {
            return null;
        }
    }

    // 2. 회원가입 (상세 정보는 선택 입력)
    public boolean joinMember(MemberDto dto) {
        String fullAddress = "";
        if (dto.getPostcode() != null && !dto.getPostcode().trim().isEmpty()) {
            String addr = dto.getAddress() != null ? dto.getAddress().trim() : "";
            String detail = dto.getDetailAddress() != null ? dto.getDetailAddress().trim() : "";
            fullAddress = ("(" + dto.getPostcode().trim() + ") " + addr + " " + detail).trim();
        } else if (dto.getAddress() != null && !dto.getAddress().trim().isEmpty()) {
            fullAddress = dto.getAddress().trim();
        }

        String nickname = (dto.getNickname() != null && !dto.getNickname().trim().isEmpty())
                ? dto.getNickname().trim()
                : dto.getName();

        String sql = "INSERT INTO member (id, pw, nickname, name, email, address, birth_date, interests, intro, role, provider) "
                   + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'USER', 'LOCAL')";
        return template.update(sql,
            dto.getId(),
            dto.getPw(),
            nickname,
            dto.getName(),
            dto.getEmail() != null ? dto.getEmail() : "",
            fullAddress,
            dto.getBirthDate() != null ? dto.getBirthDate() : "",
            dto.getInterests() != null ? dto.getInterests() : "",
            dto.getIntro() != null ? dto.getIntro() : ""
        ) > 0;
    }

    // 3. 관리자: 전체 회원 목록
    public List<MemberDto> getMemberList() {
        String sql = "SELECT id, nickname, name, email, address, birth_date, interests, intro, role, provider, join_date FROM member ORDER BY join_date DESC";
        return template.query(sql, new BeanPropertyRowMapper<>(MemberDto.class));
    }

    // 4. 관리자: 회원 권한 변경 (USER <-> ADMIN)
    public boolean updateRole(String id, String role) {
        String sql = "UPDATE member SET role = ? WHERE id = ?";
        return template.update(sql, role, id) > 0;
    }

    // 5. 관리자: 회원 삭제
    public boolean deleteMember(String id) {
        String sql = "DELETE FROM member WHERE id = ?";
        return template.update(sql, id) > 0;
    }

    // 6. 아이디로 회원 단건 조회
    public MemberDto findById(String id) {
        String sql = "SELECT id, nickname, name, email, address, birth_date, interests, intro, role, provider, join_date FROM member WHERE id = ?";
        try {
            return template.queryForObject(sql, new BeanPropertyRowMapper<>(MemberDto.class), id);
        } catch (EmptyResultDataAccessException e) {
            return null;
        }
    }

    // 7. 소셜 회원 조회 / 자동 회원가입
    public MemberDto findOrCreateSocialMember(String id, String name, String provider) {
        MemberDto existing = findById(id);
        if (existing != null) return existing;

        String sql = "INSERT INTO member (id, pw, nickname, name, email, role, provider) VALUES (?, 'SOCIAL', ?, ?, '', 'USER', ?)";
        template.update(sql, id, name, name, provider);
        return findById(id);
    }
}