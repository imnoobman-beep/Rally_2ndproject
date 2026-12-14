package com.rally.member.controller;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.rally.member.dao.MemberDao;
import com.rally.member.dto.MemberDto;

@RestController
@RequestMapping("/api/members")
@CrossOrigin(origins = "*")
public class MemberController {

    private final MemberDao dao = new MemberDao();

    // 1. 일반 로그인
    @PostMapping("/login")
    public Map<String, Object> login(@RequestBody Map<String, String> body) {
        Map<String, Object> res = new HashMap<>();
        String id = body.getOrDefault("id", "").trim();
        String pw = body.getOrDefault("pw", "").trim();

        MemberDto user = dao.login(id, pw);
        if (user != null) {
            res.put("success", true);
            res.put("user", user);
        } else {
            res.put("success", false);
            res.put("message", "아이디 또는 비밀번호가 일치하지 않습니다.");
        }
        return res;
    }

    // 2. 회원가입
    @PostMapping("/join")
    public Map<String, Object> join(@RequestBody MemberDto dto) {
        Map<String, Object> res = new HashMap<>();
        if (dto.getId() == null || dto.getId().trim().isEmpty()) {
            res.put("success", false);
            res.put("message", "아이디를 입력하세요.");
            return res;
        }
        if (dao.findById(dto.getId().trim()) != null) {
            res.put("success", false);
            res.put("message", "이미 사용 중인 아이디입니다.");
            return res;
        }
        if (dto.getPatternCode() == null) {
            dto.setPatternCode("");
        }
        boolean ok = dao.joinMember(dto);
        res.put("success", ok);
        res.put("message", ok ? "회원가입이 완료되었습니다." : "회원가입에 실패했습니다.");
        return res;
    }

    // 3. 관리자: 전체 회원 목록 조회
    @GetMapping
    public List<MemberDto> listMembers() {
        return dao.getMemberList();
    }

    // 4. 관리자: 회원 권한 변경
    @PutMapping("/{id}/role")
    public Map<String, Object> updateRole(
            @PathVariable("id") String id,
            @RequestBody Map<String, String> body) {
        Map<String, Object> res = new HashMap<>();
        boolean ok = dao.updateRole(id, body.get("role"));
        res.put("success", ok);
        return res;
    }

    // 5. 관리자: 회원 삭제
    @DeleteMapping("/{id}")
    public Map<String, Object> deleteMember(@PathVariable("id") String id) {
        Map<String, Object> res = new HashMap<>();
        boolean ok = dao.deleteMember(id);
        res.put("success", ok);
        return res;
    }

    // 6. Tomcat 환경변수에 등록한 소셜 로그인 ID 3개 반환
    @GetMapping("/oauth/keys")
    public Map<String, String> getOAuthKeys() {
        Map<String, String> keys = new HashMap<>();
        keys.put("kakao", System.getenv("KAKAO_LOGIN_ID"));
        keys.put("naver", System.getenv("NAVER_LOGIN_ID"));
        keys.put("google", System.getenv("GOOGLE_LOGIN_ID"));
        return keys;
    }

    // 7. 소셜 로그인 회원 조회 또는 자동 회원가입
    @PostMapping("/social")
    public Map<String, Object> socialLogin(@RequestBody Map<String, String> body) {
        Map<String, Object> res = new HashMap<>();
        MemberDto user = dao.findOrCreateSocialMember(
            body.get("id"),
            body.get("name"),
            body.get("provider")
        );
        if (user != null) {
            res.put("success", true);
            res.put("user", user);
        } else {
            res.put("success", false);
            res.put("message", "소셜 회원 처리 중 오류가 발생했습니다.");
        }
        return res;
    }
}