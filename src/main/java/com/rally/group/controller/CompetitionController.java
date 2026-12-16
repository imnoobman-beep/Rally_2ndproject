package com.rally.group.controller;

import com.rally.group.command.CompetitionCommand;
import com.rally.group.dto.GroupCompetition.*;
import com.rally.group.security.GroupActor;
import java.util.List;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/competitions")
public class CompetitionController {
    private final CompetitionCommand competitions;
    private final GroupActor actors;

    public CompetitionController(CompetitionCommand competitions, GroupActor actors) {
        this.competitions = competitions;
        this.actors = actors;
    }

    @GetMapping
    public List<Header> list(HttpServletRequest request) {
        return competitions.list(actors.require(request));
    }

    @PostMapping
    public Detail create(@RequestBody Input input, HttpServletRequest request) {
        return competitions.create(actors.require(request), input);
    }

    @GetMapping("/{id}")
    public Detail detail(@PathVariable("id") long id, HttpServletRequest request) {
        return competitions.detail(id, actors.require(request));
    }

    @PostMapping("/{id}/clubs/{clubId}")
    public Detail invite(@PathVariable("id") long id, @PathVariable("clubId") long clubId, HttpServletRequest request) {
        return competitions.invite(id, clubId, actors.require(request));
    }

    @PutMapping("/{id}/clubs/{clubId}")
    public Detail respond(@PathVariable("id") long id, @PathVariable("clubId") long clubId,
            @RequestBody Response body, HttpServletRequest request) {
        return competitions.respond(id, clubId, actors.require(request), body.status);
    }

    @DeleteMapping("/{id}/clubs/{clubId}")
    public Detail withdraw(@PathVariable("id") long id, @PathVariable("clubId") long clubId, HttpServletRequest request) {
        return competitions.withdraw(id, clubId, actors.require(request));
    }

    @PostMapping("/{id}/fixtures")
    public Detail build(@PathVariable("id") long id, HttpServletRequest request) {
        return competitions.buildFixtures(id, actors.require(request));
    }

    @PutMapping("/{id}/fixtures/{fixtureId}")
    public Detail score(@PathVariable("id") long id, @PathVariable("fixtureId") long fixtureId,
            @RequestBody Result body, HttpServletRequest request) {
        return competitions.score(id, fixtureId, actors.require(request), body.firstScore, body.secondScore);
    }

    @PutMapping("/{id}/cancel")
    public Detail cancel(@PathVariable("id") long id, HttpServletRequest request) {
        return competitions.cancel(id, actors.require(request));
    }

    public static class Response {
        public Invitation status;
    }

    public static class Result {
        public Integer firstScore, secondScore;
    }
}
