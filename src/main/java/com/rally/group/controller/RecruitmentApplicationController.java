package com.rally.group.controller;

import com.rally.group.service.RecruitmentApplicationService;
import com.rally.group.dto.RecruitmentActivity;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.security.GroupActor;
import java.util.List;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/recruitments")
public class RecruitmentApplicationController {
    private final RecruitmentApplicationService service;
    private final GroupActor actors;

    public RecruitmentApplicationController(RecruitmentApplicationService service, GroupActor actors) {
        this.service = service;
        this.actors = actors;
    }

    @GetMapping("/mine")
    public List<RecruitmentActivity> mine(HttpServletRequest request) {
        return service.mine(actors.require(request));
    }

    @GetMapping("/{id}/activity")
    public RecruitmentActivity activity(@PathVariable("id") long id, HttpServletRequest request) {
        return service.activity(id, actors.optional(request));
    }

    @PostMapping("/{id}/applications")
    public RecruitmentActivity apply(@PathVariable("id") long id,
            @RequestBody(required = false) RecruitmentActivity.Input input, HttpServletRequest request) {
        return service.apply(id, actors.require(request), input == null ? null : input.message);
    }

    @DeleteMapping("/{id}/applications/mine")
    public RecruitmentActivity cancel(@PathVariable("id") long id, HttpServletRequest request) {
        return service.cancel(id, actors.require(request));
    }

    @PutMapping("/{id}/applications/{applicationId}")
    public RecruitmentActivity decide(@PathVariable("id") long id, @PathVariable("applicationId") long applicationId,
            @RequestBody Decision body, HttpServletRequest request) {
        return service.decide(id, applicationId, actors.require(request), body.status);
    }

    public static class Decision {
        public Status status;
    }
}
