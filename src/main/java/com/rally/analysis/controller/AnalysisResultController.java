package com.rally.analysis.controller;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import java.util.UUID;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.rally.analysis.service.AnalysisService;

@RestController
@CrossOrigin(origins="http://localhost:5000", allowCredentials="true")
public class AnalysisResultController {
    private final AnalysisService service;
    private final ObjectMapper mapper = new ObjectMapper();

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
        Path dir = Path.of("C:/rally/result", id.toString());
        Path file = dir.resolve("statistics.json");
        if (!Files.isRegularFile(file))
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        ObjectNode body = mapper.createObjectNode();
        body.set("statistics", mapper.readTree(file.toFile()));
        Path image = dir.resolve("heatmap.png");
        if (Files.isRegularFile(image))
            body.put("heatmap", Base64.getEncoder().encodeToString(Files.readAllBytes(image)));
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(body);
    }
}
