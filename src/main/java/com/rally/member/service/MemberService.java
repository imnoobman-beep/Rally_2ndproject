package com.rally.member.service;

import java.util.List;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import com.rally.member.dao.MemberDao;
import com.rally.member.dto.MemberDto;

@Service
public class MemberService {

    @Autowired
    private MemberDao memberDao;

    // 1. 일반 로그인
    public MemberDto login(String id, String pw) {
        return memberDao.login(id, pw);
    }

    // 2. 회원가입
    public boolean join(MemberDto dto) {
        return memberDao.joinMember(dto);
    }

    // 3. 전체 회원 목록 조회
    public List<MemberDto> getMemberList() {
        return memberDao.getMemberList();
    }

    // 4. 관리자 권한 변경
    public boolean updateAdminRole(String id, String role) {
        return memberDao.updateRole(id, role);
    }

    // 5. 관리자 회원 삭제
    public boolean deleteMember(String id) {
        return memberDao.deleteMember(id);
    }

    // 6. 소셜 로그인 / 자동 회원가입
    public MemberDto socialLogin(String id, String name, String provider) {
        return memberDao.findOrCreateSocialMember(id, name, provider);
    }
    
}