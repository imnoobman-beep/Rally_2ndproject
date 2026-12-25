package com.rally.group.controller;

import com.rally.group.dto.RecruitmentTalk;
import com.rally.group.security.GroupActor;
import com.rally.group.service.RecruitmentTalkService;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/recruitments/{id}/talk")
public class RecruitmentTalkController {
    private final RecruitmentTalkService service;
    private final GroupActor actors;

    public RecruitmentTalkController(RecruitmentTalkService service, GroupActor actors) {
        this.service = service;
        this.actors = actors;
    }

    @GetMapping
    public RecruitmentTalk view(@PathVariable("id") long id, @RequestParam(name = "before", required = false) Long before,
            HttpServletRequest request) {
        return service.view(id, actors.require(request), before);
    }

    @PostMapping
    public RecruitmentTalk write(@PathVariable("id") long id, @RequestBody NewMessage input, HttpServletRequest request) {
        return service.write(id, actors.require(request), input.body);
    }

    @DeleteMapping("/{messageId}")
    public RecruitmentTalk delete(@PathVariable("id") long id, @PathVariable("messageId") long messageId,
            HttpServletRequest request) {
        return service.delete(id, messageId, actors.require(request));
    }

    public static class NewMessage {
        public String body;
    }
}
