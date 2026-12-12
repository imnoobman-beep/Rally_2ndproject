package com.rally.group.controller;

import com.rally.group.command.ClubCommand;
import com.rally.group.dto.ClubDto;
import com.rally.group.security.GroupActor;
import java.util.List;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/clubs")
public class ClubController {
    private final ClubCommand command;
    private final GroupActor actors;

    public ClubController(ClubCommand command, GroupActor actors) {
        this.command = command;
        this.actors = actors;
    }

    @GetMapping
    public List<ClubDto> search(@RequestParam(name = "name", defaultValue = "") String name,
            @RequestParam(name = "region", defaultValue = "") String region) {
        return command.search(name, region);
    }

    @GetMapping("/{id}")
    public ClubDto.Detail detail(@PathVariable("id") long id, HttpServletRequest request) {
        return command.detail(id, actors.optional(request));
    }
}
