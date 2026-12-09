package com.rally.match.controller;

import com.rally.match.command.MatchCommand;
import com.rally.match.dto.MatchDto;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/matches")
public class MatchController {
    private final MatchCommand command;

    public MatchController(MatchCommand command) {
        this.command = command;
    }

    @GetMapping
    public List<MatchDto> list() {
        return command.list();
    }
}
