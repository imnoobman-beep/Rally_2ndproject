package com.rally.analysis.controller;

import java.io.IOException;
import java.util.UUID;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.rally.analysis.service.AnalysisService;

@RestController
@CrossOrigin(origins="http://localhost:5000", allowCredentials="true")
public class AnalysisResultController {
    private final AnalysisService service;

    public AnalysisResultController(AnalysisService service) {
        this.service = service;
    }

    @GetMapping("/api/analyses/{id}/result")
    public ResponseEntity<ObjectNode> result(@PathVariable("id") UUID id,
            @SessionAttribute(name="loginId", required=false) String member) throws IOException {
        if (member == null || member.isBlank())
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        if (service.list(member).stream().noneMatch(row -> id.toString().equals(row.getVideoId())))
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        ObjectNode body = service.result(id);
        if (body == null)
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(body);
    }
}
