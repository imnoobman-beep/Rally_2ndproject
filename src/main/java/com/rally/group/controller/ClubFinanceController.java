package com.rally.group.controller;

import com.rally.group.service.ClubFinanceService;
import com.rally.group.dto.ClubFinance;
import com.rally.group.dto.ClubFinance.*;
import com.rally.group.security.GroupActor;
import java.util.Map;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/clubs/{clubId}/finance")
public class ClubFinanceController {
    private final ClubFinanceService finance;
    private final GroupActor actors;

    public ClubFinanceController(ClubFinanceService finance, GroupActor actors) {
        this.finance = finance;
        this.actors = actors;
    }

    @GetMapping
    public ClubFinance view(@PathVariable("clubId") long clubId,
            @RequestParam(name = "month", required = false) String month, HttpServletRequest request) {
        return finance.view(clubId, actors.require(request), month);
    }

    @PostMapping("/charges")
    public Map<String, Boolean> issue(@PathVariable("clubId") long clubId, @RequestBody ChargeInput body,
            HttpServletRequest request) {
        finance.issue(clubId, actors.require(request), body);
        return Map.of("saved", true);
    }

    @PutMapping("/charges/{lineId}")
    public Map<String, Boolean> payment(@PathVariable("clubId") long clubId, @PathVariable("lineId") long lineId,
            @RequestBody Payment body, HttpServletRequest request) {
        finance.markPaid(clubId, lineId, actors.require(request), body.paid);
        return Map.of("saved", true);
    }

    @PostMapping("/entries")
    public Map<String, Boolean> record(@PathVariable("clubId") long clubId, @RequestBody EntryInput body,
            HttpServletRequest request) {
        finance.addEntry(clubId, actors.require(request), body);
        return Map.of("saved", true);
    }

    public static class Payment {
        public Boolean paid;
    }
}
