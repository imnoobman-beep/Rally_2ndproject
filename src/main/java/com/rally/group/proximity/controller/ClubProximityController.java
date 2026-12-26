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
@RequestMapping("/api/groups/proximity")
public class ClubProximityController {
    private final ClubProximityService service;
    private final GroupActor actors;
    public ClubProximityController(ClubProximityService service, GroupActor actors) {
        this.service = service;
        this.actors = actors;
    }

    @GetMapping("/setting")
    public Setting setting(HttpServletRequest request) {
        return service.setting(actors.require(request));
    }

    @PutMapping("/setting")
    public Setting change(@RequestBody Setting input, HttpServletRequest request) {
        return service.change(actors.require(request), input);
    }

    @PostMapping("/start")
    public Lease start(HttpServletRequest request) {
        return service.start(actors.require(request));
    }

    @PostMapping("/stop")
    public Map<String, Boolean> stop(@RequestBody StopInput input, HttpServletRequest request) {
        service.stop(actors.require(request), input == null ? null : input.ownToken);
        return Map.of("stopped", true);
    }

    @PostMapping("/peers/check")
    public Eligibility check(@RequestBody TokenInput input, HttpServletRequest request) {
        return service.checkPeer(actors.require(request), input);
    }

    @PostMapping("/status")
    public Map<String, Boolean> status(@RequestBody StopInput input, HttpServletRequest request) {
        service.requireActive(actors.require(request), input == null ? null : input.ownToken);
        return Map.of("active", true);
    }

    @PostMapping("/observations")
    public ObservationResult observe(@RequestBody ObservationInput input, HttpServletRequest request) {
        return service.observe(actors.require(request), input);
    }

    @GetMapping("/history")
    public List<Activity> history(@RequestParam(value = "fromMs", required = false) Long fromMs,
            @RequestParam(value = "toMs", required = false) Long toMs, HttpServletRequest request) {
        return service.history(actors.require(request), fromMs, toMs);
    }

    @GetMapping("/history/summary")
    public DayHistory dayHistory(@RequestParam("fromMs") long fromMs, @RequestParam("toMs") long toMs,
            HttpServletRequest request) {
        return service.dayHistory(actors.require(request), fromMs, toMs);
    }

    @ExceptionHandler(GroupActionException.class)
    public ResponseEntity<Map<String, String>> error(GroupActionException error) {
        return ResponseEntity.status(error.status).body(Map.of("message", error.getMessage()));
    }
}
