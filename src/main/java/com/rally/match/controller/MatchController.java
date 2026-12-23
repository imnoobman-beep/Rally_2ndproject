package com.rally.match.controller;

import java.util.Collections;
import java.util.List;
import java.util.Map;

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

import com.rally.match.dto.MatchDto;
import com.rally.match.dto.VenueReviewDto;
import com.rally.match.service.MatchService;

@RestController
@RequestMapping("/api/matches")
@CrossOrigin(origins = "*")
public class MatchController {

    @Autowired
    private MatchService matchService;

    @GetMapping
    public List<MatchDto> listMatches(@RequestParam(value = "memberId", defaultValue = "test") String memberId) {
        return matchService.getMatches(memberId);
    }

    @PostMapping
    public Map<String, Object> createMatch(@RequestBody MatchDto dto) {
        long id = matchService.createMatch(dto);
        return Map.of("ok", true, "id", id);
    }

    @PutMapping("/{id}/result")
    public Map<String, Object> completeMatch(@PathVariable("id") Long id, @RequestBody Map<String, Integer> body) {
        int myScore = body.containsKey("myScore") ? body.get("myScore") : 0;
        int opponentScore = body.containsKey("opponentScore") ? body.get("opponentScore") : 0;
        matchService.completeMatch(id, myScore, opponentScore);
        return Collections.singletonMap("ok", true);
    }

    @DeleteMapping("/{id}")
    public Map<String, Object> deleteMatch(@PathVariable("id") Long id) {
        matchService.deleteMatch(id);
        return Collections.singletonMap("ok", true);
    }

    @PostMapping("/{id}/join")
    public Map<String, Object> joinMatch(
            @PathVariable("id") Long id,
            @RequestParam(value = "memberId", defaultValue = "test") String memberId) {
        matchService.joinMatch(id, memberId);
        return Collections.singletonMap("ok", true);
    }

    @DeleteMapping("/{id}/join")
    public Map<String, Object> cancelJoin(
            @PathVariable("id") Long id,
            @RequestParam(value = "memberId", defaultValue = "test") String memberId) {
        matchService.cancelJoin(id, memberId);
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
    public Map<String, Object> submitReview(@PathVariable("id") Long id, @RequestBody VenueReviewDto review) {
        return matchService.submitReview(id, review);
    }
}