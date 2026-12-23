package com.rally.group.proximity.controller;

import com.rally.group.exception.GroupActionException;
import com.rally.group.proximity.dto.ClubProximity.*;
import com.rally.group.proximity.service.ClubProximityService;
import com.rally.group.security.GroupActor;
import java.util.List;
import java.util.Map;
import javax.servlet.http.HttpServletRequest;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/clubs/{clubId}/proximity")
public class ClubProximityController {
    private final ClubProximityService service;
    private final GroupActor actors;
    public ClubProximityController(ClubProximityService service, GroupActor actors) {
        this.service = service;
        this.actors = actors;
    }

    @PostMapping("/start")
    public Lease start(@PathVariable("clubId") long clubId, HttpServletRequest request) {
        return service.start(clubId, actors.require(request));
    }

    @PostMapping("/stop")
    public Map<String, Boolean> stop(@PathVariable("clubId") long clubId,
            @RequestBody StopInput input, HttpServletRequest request) {
        service.stop(clubId, actors.require(request), input == null ? null : input.ownToken);
        return Map.of("stopped", true);
    }

    @PostMapping("/peers/check")
    public Eligibility check(@PathVariable("clubId") long clubId,
            @RequestBody TokenInput input, HttpServletRequest request) {
        return service.checkPeer(clubId, actors.require(request), input);
    }

    @PostMapping("/status")
    public Map<String, Boolean> status(@PathVariable("clubId") long clubId,
            @RequestBody StopInput input, HttpServletRequest request) {
        service.requireActive(clubId, actors.require(request), input == null ? null : input.ownToken);
        return Map.of("active", true);
    }

    @PostMapping("/observations")
    public ObservationResult observe(@PathVariable("clubId") long clubId,
            @RequestBody ObservationInput input, HttpServletRequest request) {
        return service.observe(clubId, actors.require(request), input);
    }

    @GetMapping("/history")
    public List<Activity> history(@PathVariable("clubId") long clubId,
            @RequestParam(value = "fromMs", required = false) Long fromMs,
            @RequestParam(value = "toMs", required = false) Long toMs, HttpServletRequest request) {
        return service.history(clubId, actors.require(request), fromMs, toMs);
    }

    @GetMapping("/history/summary")
    public DayHistory dayHistory(@PathVariable("clubId") long clubId,
            @RequestParam("fromMs") long fromMs, @RequestParam("toMs") long toMs,
            HttpServletRequest request) {
        return service.dayHistory(clubId, actors.require(request), fromMs, toMs);
    }

    @ExceptionHandler(GroupActionException.class)
    public ResponseEntity<Map<String, String>> error(GroupActionException error) {
        return ResponseEntity.status(error.status).body(Map.of("message", error.getMessage()));
    }
}
