package com.rally.match.controller;

import java.util.Collections;
import java.util.List;
import java.util.Map;

import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

import com.rally.match.dto.MatchDto;
import com.rally.match.dto.MatchJournalDto;
import com.rally.match.dto.MatchScoreDto;
import com.rally.match.dto.VenueReviewDto;
import com.rally.match.service.MatchService;

@RestController
@RequestMapping("/api/matches")
@CrossOrigin(originPatterns = {"http://localhost:[*]", "http://127.0.0.1:[*]"}, allowCredentials = "true")
public class MatchController {

    @Autowired
    private MatchService matchService;

    @GetMapping
    public List<MatchDto> listMatches(HttpServletRequest request) {
        return matchService.getVisibleMatches(optionalLoginId(request));
    }

    @PostMapping
    public Map<String, Object> createMatch(@RequestBody MatchDto dto, HttpServletRequest request) {
        dto.setHostId(ownId(dto.getHostId(), request));
        long id = matchService.createMatch(dto);
        return Map.of("ok", true, "id", id);
    }

    @PutMapping("/{id}/result")
    public Map<String, Object> saveScore(@PathVariable("id") Long id, @RequestBody MatchScoreDto score,
            HttpServletRequest request) {
        int version = matchService.saveScore(id, loginId(request), score);
        return Map.of("ok", true, "version", version);
    }

    // 참여자들이 함께 보는 경기 활동 기록
    @GetMapping("/{id}/activities")
    public List<MatchJournalDto> activities(@PathVariable("id") Long id, HttpServletRequest request) {
        return matchService.getActivities(id, loginId(request));
    }

    @PutMapping("/{id}/activities")
    public Map<String, Object> saveActivity(@PathVariable("id") Long id, @RequestBody MatchJournalDto entry,
            HttpServletRequest request) {
        matchService.saveActivity(id, loginId(request), entry);
        return Collections.singletonMap("ok", true);
    }

    // 본인만 보는 경기 후 자기 리뷰
    @GetMapping("/self-reviews")
    public List<MatchJournalDto> selfReviews(HttpServletRequest request) {
        return matchService.getSelfReviews(loginId(request));
    }

    @PutMapping("/{id}/self-review")
    public Map<String, Object> saveSelfReview(@PathVariable("id") Long id, @RequestBody MatchJournalDto entry,
            HttpServletRequest request) {
        matchService.saveSelfReview(id, loginId(request), entry);
        return Collections.singletonMap("ok", true);
    }

    // 앱이 보낸 아이디가 아니라 서버의 로그인 정보로 작성자를 확인합니다.
    private String loginId(HttpServletRequest request) {
        String id = optionalLoginId(request);
        if (id == null) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Login required");
        return id;
    }

    // 앱이 보낸 아이디는 로그인한 회원과 같은지 확인만 합니다.
    private String ownId(String claimed, HttpServletRequest request) {
        String id = loginId(request);
        if (claimed != null && !claimed.isEmpty() && !claimed.equals(id)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Own account only");
        }
        return id;
    }

    private String optionalLoginId(HttpServletRequest request) {
        HttpSession session = request.getSession(false);
        Object id = session == null ? null : session.getAttribute("loginId");
        return id instanceof String && !((String) id).isBlank() ? (String) id : null;
    }

    @DeleteMapping("/{id}")
    public Map<String, Object> deleteMatch(@PathVariable("id") Long id, HttpServletRequest request) {
        matchService.deleteMatch(id, loginId(request));
        return Collections.singletonMap("ok", true);
    }

    @PostMapping("/{id}/join")
    public Map<String, Object> joinMatch(
            @PathVariable("id") Long id,
            @RequestParam(value = "memberId", required = false) String memberId,
            HttpServletRequest request) {
        matchService.joinMatch(id, ownId(memberId, request));
        return Collections.singletonMap("ok", true);
    }

    @DeleteMapping("/{id}/join")
    public Map<String, Object> cancelJoin(
            @PathVariable("id") Long id,
            @RequestParam(value = "memberId", required = false) String memberId,
            HttpServletRequest request) {
        matchService.cancelJoin(id, ownId(memberId, request));
        return Collections.singletonMap("ok", true);
    }

    @GetMapping("/places")
    @SuppressWarnings("rawtypes")
    public List searchPlaces(
            @RequestParam(value = "query", defaultValue = "") String query,
            @RequestParam(value = "venueType", defaultValue = "전체") String venueType,
            @RequestParam(value = "strict", defaultValue = "false") boolean strict) {
        return matchService.searchPlaces(query, venueType, strict);
    }

    @GetMapping("/reviews")
    public List<VenueReviewDto> getVenueReviews(
            @RequestParam(value = "venueType", defaultValue = "전체") String venueType,
            @RequestParam(value = "keyword", defaultValue = "") String keyword) {
        return matchService.getVenueReviews(venueType, keyword);
    }

    @PostMapping("/{id}/reviews")
    public Map<String, Object> submitReview(@PathVariable("id") Long id, @RequestBody VenueReviewDto review,
            HttpServletRequest request) {
        return matchService.submitReview(id, loginId(request), review);
    }
}