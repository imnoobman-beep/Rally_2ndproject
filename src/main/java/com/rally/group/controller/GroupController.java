package com.rally.group.controller;

import com.rally.group.command.GroupCommand;
import com.rally.group.dto.GroupDto;
import org.springframework.web.bind.annotation.*;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;

@RestController
@RequestMapping("/api/groups")
public class GroupController {
    private final GroupCommand command;

    public GroupController(GroupCommand command) {
        this.command = command;
    }

    @GetMapping
    public List<GroupDto> list() {
        return command.list();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public void create(@RequestBody Map<String, String> body) {
        command.create(body.get("title"));
    }

    @ExceptionHandler(IllegalArgumentException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> invalidTitle(IllegalArgumentException error) {
        return Map.of("message", error.getMessage());
    }
}
