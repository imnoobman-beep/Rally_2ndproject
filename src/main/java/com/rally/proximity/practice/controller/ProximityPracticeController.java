package com.rally.proximity.practice.controller;

import com.rally.proximity.practice.dto.ProximityPracticeSession;
import com.rally.proximity.practice.service.ProximityPracticeService;
import java.util.List;
import org.springframework.context.annotation.Profile;
import org.springframework.web.bind.annotation.*;

/** ble-practice Spring 프로필에서만 실습용 API를 활성화한다. */
@RestController
@Profile("ble-practice")
@RequestMapping("/api/practice/proximity")
public class ProximityPracticeController {
    private final ProximityPracticeService service;

    public ProximityPracticeController(ProximityPracticeService service) {
        this.service = service;
    }

    @PostMapping
    public ProximityPracticeSession save(@RequestBody ProximityPracticeSession.Input input) {
        return service.save(input);
    }

    @GetMapping
    public List<ProximityPracticeSession> list(@RequestParam("observerId") int observerId) {
        return service.findByObserver(observerId);
    }
}
