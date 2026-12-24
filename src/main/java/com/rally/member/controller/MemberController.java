package com.rally.member.controller;

import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.client.RestClientException;

import com.rally.member.dto.MemberDto;
import com.rally.member.service.KakaoLoginVerifier;
import com.rally.member.service.MemberService;
import com.rally.member.service.SocialTokenVerifier;

@RestController
@RequestMapping("/api/members")
@CrossOrigin(originPatterns = {"http://localhost:[*]", "http://127.0.0.1:[*]"}, allowCredentials = "true")
public class MemberController {

    @Autowired
    private MemberService memberService;
    @Autowired private com.rally.admin.AdminAccess adminAccess;
    @Autowired private com.rally.admin.AdminController adminController;

    @Autowired
    private KakaoLoginVerifier kakaoLoginVerifier;

    @Autowired
    private SocialTokenVerifier socialTokenVerifier;
    
    private String readKey(String name) {
        String value = System.getenv(name);
        if (value == null || value.isBlank()) {
            value = System.getProperty(name);
        }
        return value != null ? value.trim() : "";
    }

    // Android OAuth client and backend audience must be from the same Google project.
    // This is a public web client identifier, not a client secret.
    private String googleAndroidWebClientId() {
        String configured = readKey("GOOGLE_ANDROID_WEB_CLIENT_ID");
        return configured.isBlank()
                ? "854054133626-8ll2sn21afrr9g3d4gch1hrcanvsrk05.apps.googleusercontent.com"
                : configured;
    }

    // 0. 소셜 로그인 키 조회 (GET /api/members/oauth/keys)
    @GetMapping("/oauth/keys")
    public Map<String, String> oauthKeys() {
        Map<String, String> keys = new HashMap<>();
        keys.put("kakao", readKey("KAKAO_LOGIN_ID"));
        keys.put("naver", readKey("NAVER_LOGIN_ID"));
        keys.put("google", readKey("GOOGLE_LOGIN_ID"));
        keys.put("googleAndroid", googleAndroidWebClientId());
        return keys;
    }

    // 로그인 유지 확인 (GET /api/members/me)
    @GetMapping("/me")
    public ResponseEntity<Map<String, Object>> me(HttpServletRequest request) {
        HttpSession session = request.getSession(false);
        Object id = session == null ? null : session.getAttribute("loginId");
        MemberDto user = id instanceof String ? memberService.findById((String) id) : null;
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("success", false));
        }
        return ResponseEntity.ok(Map.of("success", true, "user", user));
    }

    // 1. 일반 로그인 (POST /api/members/login)
    @PostMapping("/login")
    public Map<String, Object> login(
            @RequestBody Map<String, String> params,
            HttpServletRequest request) {

        Map<String, Object> res = new HashMap<>();

        MemberDto user = memberService.login(
                params.get("id"),
                params.get("pw")
        );

        if (user != null) {

            // 기존 세션 확인
            HttpSession oldSession = request.getSession(false);

            // 기존 세션 제거
            if (oldSession != null) {
                oldSession.invalidate();
            }

            // 새로운 세션 생성
            HttpSession session = request.getSession(true);

            // 로그인한 회원 아이디 저장
            session.setAttribute("loginId", user.getId());

            // 로그인 성공
            res.put("success", true);
            res.put("user", user);

        } else {

            res.put("success", false);
            res.put(
                    "message",
                    "아이디 또는 비밀번호가 일치하지 않습니다."
            );
        }

        return res;
    }
 // 로그아웃
    @PostMapping("/logout")
    public Map<String, Object> logout(
            HttpServletRequest request) {

        Map<String, Object> res = new HashMap<>();

        // 기존 세션 확인
        HttpSession session = request.getSession(false);

        // 세션 삭제
        if (session != null) {
            session.invalidate();
        }

        res.put("success", true);

        return res;
    }

    // 2. 회원가입 (POST /api/members/join)
    @PostMapping("/join")
    public Map<String, Object> join(@RequestBody MemberDto dto) {
        Map<String, Object> res = new HashMap<>();
        if (dto.getId() != null &&
                dto.getId().trim().toLowerCase(Locale.ROOT).matches("^(kakao_|naver_|google_).*")) {
            return Map.of("success", false, "message", "소셜 로그인 전용 ID는 사용할 수 없습니다.");
        }
        boolean success = memberService.join(dto);
        res.put("success", success);
        if (!success) {
            res.put("message", "회원가입에 실패했습니다. (중복된 아이디 등)");
        }
        return res;
    }
    

    // Kakao mobile and updated web clients use provider-verified tokens.
    @PostMapping("/social/kakao")
    public Map<String, Object> kakaoLogin(@RequestBody Map<String, String> params,
            HttpServletRequest request) {
        final KakaoLoginVerifier.Identity verified;
        try {
            verified = kakaoLoginVerifier.verify(params.get("accessToken"));
        } catch (RestClientException | IllegalArgumentException e) {
            // Do not log or return the token or upstream error body.
            return Map.of("success", false, "message", "카카오 인증을 확인하지 못했습니다.");
        }
        MemberDto user = memberService.socialLogin(verified.memberId, verified.name, "KAKAO");
        if (user == null || !"KAKAO".equalsIgnoreCase(user.getProvider())) {
            return Map.of("success", false, "message", "카카오 회원 정보를 확인할 수 없습니다.");
        }
        HttpSession oldSession = request.getSession(false);
        if (oldSession != null) oldSession.invalidate();
        request.getSession(true).setAttribute("loginId", user.getId());
        return Map.of("success", true, "user", user);
    }

    @PostMapping("/social/google")
    public Map<String, Object> googleLogin(@RequestBody Map<String, String> params,
            HttpServletRequest request) {
        try {
            return verifiedSocial(socialTokenVerifier.verifyGoogle(params.get("idToken"),
                    googleAndroidWebClientId()), "GOOGLE", request);
        } catch (RestClientException | IllegalArgumentException e) {
            return Map.of("success", false, "message", "구글 인증을 확인하지 못했습니다. 구글 클라이언트 ID를 확인해 주세요.");
        }
    }

    @PostMapping("/social/naver")
    public Map<String, Object> naverLogin(@RequestBody Map<String, String> params,
            HttpServletRequest request) {
        try {
            return verifiedSocial(socialTokenVerifier.verifyNaver(params.get("idToken"),
                    params.get("accessToken"), readKey("NAVER_LOGIN_ID")), "NAVER", request);
        } catch (RestClientException | IllegalArgumentException e) {
            return Map.of("success", false, "message", "네이버 인증을 확인하지 못했습니다.");
        }
    }

    // Browser SDK compatibility. Accept tokens instead of unverified client-supplied IDs.
    @PostMapping("/social")
    public Map<String, Object> socialLogin(@RequestBody Map<String, String> params,
            HttpServletRequest request) {
        try {
            String provider = params.get("provider");
            if ("NAVER_TOKEN".equals(provider)) {
                return verifiedSocial(socialTokenVerifier.verifyNaverWeb(params.get("accessToken")), "NAVER", request);
            }
            if ("GOOGLE_TOKEN".equals(provider)) {
                return verifiedSocial(socialTokenVerifier.verifyGoogleWeb(params.get("accessToken"),
                        readKey("GOOGLE_LOGIN_ID")), "GOOGLE", request);
            }
        } catch (RestClientException | IllegalArgumentException e) {
            return Map.of("success", false, "message", "소셜 인증을 확인하지 못했습니다.");
        }
        return Map.of("success", false, "message", "인증 토큰이 필요합니다. 최신 클라이언트를 사용해 주세요.");
    }

    private Map<String, Object> verifiedSocial(KakaoLoginVerifier.Identity identity,
            String provider, HttpServletRequest request) {
        MemberDto user = memberService.socialLogin(identity.memberId, identity.name, provider);
        if (user == null || !provider.equalsIgnoreCase(user.getProvider())) {
            return Map.of("success", false, "message", "소셜 회원 정보를 확인할 수 없습니다.");
        }
        HttpSession oldSession = request.getSession(false);
        if (oldSession != null) oldSession.invalidate();
        request.getSession(true).setAttribute("loginId", user.getId());
        return Map.of("success", true, "user", user);
    }

    // 4. 회원 목록 조회 (GET /api/members)
    @GetMapping
    public List<MemberDto> list(HttpServletRequest request) {
        adminAccess.requireAdmin(request);
        return memberService.getMemberList();
    }

    // 5. 관리자 권한 수정 (PUT /api/members/{id}/role)
    @PutMapping("/{id}/role")
    public Map<String, Object> admin(@PathVariable("id") String id,
                                     @RequestBody Map<String, String> params, HttpServletRequest request) {
        return adminController.update("MEMBER",id,params,request);
    }

    // 6. 관리자 회원 삭제 (DELETE /api/members/{id})
    @DeleteMapping("/{id}")
    public Map<String, Object> delete(@PathVariable("id") String id, HttpServletRequest request) {
        return adminController.deleteMember(id,request);
    }
}