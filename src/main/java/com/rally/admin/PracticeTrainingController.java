package com.rally.admin;

import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@CrossOrigin(originPatterns = {"http://localhost:[*]", "http://127.0.0.1:[*]"})
public class PracticeTrainingController {
    private final AdminDao dao;

    public PracticeTrainingController(JdbcTemplate jdbc) {
        this.dao = new AdminDao(jdbc);
    }

    @GetMapping("/api/practice-training")
    public List<Map<String,Object>> publishedRoutines() {
        return dao.publishedPracticeTraining();
    }
}
