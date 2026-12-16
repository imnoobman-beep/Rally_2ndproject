package com.rally.group.controller;

import com.rally.group.command.RecruitmentApplicationCommand;
import com.rally.group.dto.RecruitmentActivity;
import com.rally.group.dto.RecruitmentActivity.Status;
import com.rally.group.security.GroupActor;
import java.util.List;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/recruitments")
public class RecruitmentApplicationController {
    private final RecruitmentApplicationCommand command;
    private final GroupActor actors;

    public RecruitmentApplicationController(RecruitmentApplicationCommand command, GroupActor actors) {
        this.command = command;
        this.actors = actors;
    }

    @GetMapping("/mine")
    public List<RecruitmentActivity> mine(HttpServletRequest request) {
        return command.mine(actors.require(request));
    }

    @GetMapping("/{id}/activity")
    public RecruitmentActivity activity(@PathVariable("id") long id, HttpServletRequest request) {
        return command.activity(id, actors.optional(request));
    }

    @PostMapping("/{id}/applications")
    public RecruitmentActivity apply(@PathVariable("id") long id, HttpServletRequest request) {
        return command.apply(id, actors.require(request));
    }

    @DeleteMapping("/{id}/applications/mine")
    public RecruitmentActivity cancel(@PathVariable("id") long id, HttpServletRequest request) {
        return command.cancel(id, actors.require(request));
    }

    @PutMapping("/{id}/applications/{applicationId}")
    public RecruitmentActivity decide(@PathVariable("id") long id, @PathVariable("applicationId") long applicationId,
            @RequestBody Decision body, HttpServletRequest request) {
        return command.decide(id, applicationId, actors.require(request), body.status);
    }

    public static class Decision {
        public Status status;
    }
}
