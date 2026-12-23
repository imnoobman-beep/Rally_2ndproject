package com.rally.group.controller;

import com.rally.group.service.GroupService;
import com.rally.group.dto.GroupDto;
import com.rally.group.security.GroupActor;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;

@RestController
@RequestMapping("/api/groups")
public class GroupController {
    private final GroupService service;
    private final GroupActor actors;

    public GroupController(GroupService service, GroupActor actors) {
        this.service = service;
        this.actors = actors;
    }

    @GetMapping
    public List<GroupDto> list() {
        return service.list();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public void create(HttpServletRequest request, @RequestBody Map<String, String> body) {
        actors.require(request);
        service.create(body.get("title"));
    }

    @ExceptionHandler(IllegalArgumentException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> invalidTitle(IllegalArgumentException error) {
        return Map.of("message", error.getMessage());
    }
}
