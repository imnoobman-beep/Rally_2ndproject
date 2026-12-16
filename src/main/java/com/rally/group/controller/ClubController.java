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
            @RequestParam(name = "region", defaultValue = "") String region,
            @RequestParam(name = "day", defaultValue = "0") int day,
            @RequestParam(name = "period", defaultValue = "") String period,
            @RequestParam(name = "maxFee", required = false) Integer maxFee,
            @RequestParam(name = "recruiting", defaultValue = "false") boolean recruiting,
            @RequestParam(name = "sort", defaultValue = "") String sort, HttpServletRequest request) {
        return command.search(actors.optional(request), name, region, day, period, maxFee, recruiting, sort);
    }

    @GetMapping("/{id}")
    public ClubDto.Detail detail(@PathVariable("id") long id, HttpServletRequest request) {
        return command.detail(id, actors.optional(request));
    }
}
