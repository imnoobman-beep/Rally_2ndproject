package com.rally.member.controller;

import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.rally.member.service.MemberProfileService;

@RestController
@RequestMapping("/api/members/profile")
@CrossOrigin(originPatterns = {"http://localhost:[*]", "http://127.0.0.1:[*]"},
             allowedHeaders = {"Content-Type"})
public class MemberProfileController {
    private final MemberProfileService service;

    public MemberProfileController(MemberProfileService service) {
        this.service = service;
    }

    @PutMapping
    public ResponseEntity<Map<String, Object>> update(@RequestBody Map<String, String> params) {
        try {
            Map<String, Object> user = service.updateProfile(params);
            if (user == null) {
                return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(
                    Map.of("success", false, "message", "현재 비밀번호가 일치하지 않거나 일반 회원이 아닙니다."));
            }
            return ResponseEntity.ok(Map.of("success", true, "user", user));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(
                Map.of("success", false, "message", e.getMessage()));
        }
    }
}
