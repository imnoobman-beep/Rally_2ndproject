package com.rally.analysis.controller;

import com.rally.analysis.command.AnalysisCommand;
import com.rally.analysis.dto.AnalysisDto;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/analyses")
public class AnalysisController {
    private final AnalysisCommand command;

    public AnalysisController(AnalysisCommand command) {
        this.command = command;
    }

    @GetMapping
    public List<AnalysisDto> list() {
        return command.list();
    }
}
