package com.rally.group.controller;

import com.rally.group.dto.MemberLevel;
import com.rally.group.security.GroupActor;
import com.rally.group.service.MemberLevelService;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/mine/level")
public class MemberLevelController {
    private final MemberLevelService levels;
    private final GroupActor actors;

    public MemberLevelController(MemberLevelService levels, GroupActor actors) {
        this.levels = levels;
        this.actors = actors;
    }

    @GetMapping
    public MemberLevel view(HttpServletRequest request) {
        return levels.view(actors.require(request));
    }

    @PutMapping
    public MemberLevel save(@RequestBody MemberLevel input, HttpServletRequest request) {
        return levels.save(actors.require(request), input);
    }
}
