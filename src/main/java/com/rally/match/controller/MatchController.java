package com.rally.match.controller;

import com.rally.match.command.MatchCommand;
import com.rally.match.dto.MatchDto;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@CrossOrigin(origins = "*")
@RequestMapping("/api/matches")
public class MatchController {
    private final MatchCommand command;

    public MatchController(MatchCommand command) {
        this.command = command;
    }

    // 1. 경기 목록 조회: GET /api/matches
    @GetMapping
    public List<MatchDto> list() {
        return command.list();
    }

    // 2. 새 경기 등록: POST /api/matches
    @PostMapping
    public Map<String, Object> create(@RequestBody MatchDto dto) {
        boolean ok = command.create(dto);
        return Map.of("success", ok);
    }

    // 3. 경기 결과(스코어) 완료 처리: PUT /api/matches/{id}/result
    @PutMapping("/{id}/result")
    public Map<String, Object> finish(@PathVariable Long id, @RequestBody MatchDto dto) {
        boolean ok = command.finish(id, dto.getMyScore(), dto.getOpponentScore());
        return Map.of("success", ok);
    }

    // 4. 경기 삭제: DELETE /api/matches/{id}
    @DeleteMapping("/{id}")
    public Map<String, Object> delete(@PathVariable Long id) {
        boolean ok = command.delete(id);
        return Map.of("success", ok);
    }

    // 5. 장소 검색(카카오 지도 API): GET /api/matches/places?query=체육관
    @GetMapping(value = "/places", produces = "application/json; charset=UTF-8")
    public String searchPlaces(@RequestParam("query") String query) {
        return command.searchPlaces(query);
    }
}