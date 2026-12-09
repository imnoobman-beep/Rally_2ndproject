package com.rally.warmup.controller;

import com.rally.warmup.command.WarmupCommand;
import com.rally.warmup.dto.WarmupDto;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/warmups")
public class WarmupController {
    private final WarmupCommand command;

    public WarmupController(WarmupCommand command) {
        this.command = command;
    }

    @GetMapping
    public List<WarmupDto> list() {
        return command.list();
    }
}
