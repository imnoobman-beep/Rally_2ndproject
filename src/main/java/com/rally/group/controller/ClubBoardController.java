package com.rally.group.controller;

import com.rally.group.service.ClubBoardService;
import com.rally.group.dto.ClubBoard.*;
import com.rally.group.security.GroupActor;
import java.util.List;
import java.util.Map;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/clubs/{clubId}/board")
public class ClubBoardController {
    private final ClubBoardService board;
    private final GroupActor actors;

    public ClubBoardController(ClubBoardService board, GroupActor actors) {
        this.board = board;
        this.actors = actors;
    }

    @GetMapping
    public List<Entry> list(@PathVariable("clubId") long clubId,
            @RequestParam(name = "category", required = false) Category category,
            @RequestParam(name = "before", required = false) Long before, HttpServletRequest request) {
        return board.list(clubId, actors.require(request), category, before);
    }

    @PostMapping
    public Detail create(@PathVariable("clubId") long clubId, @RequestBody Input body, HttpServletRequest request) {
        return board.save(clubId, null, actors.require(request), body);
    }

    @GetMapping("/{id}")
    public Detail detail(@PathVariable("clubId") long clubId, @PathVariable("id") long id, HttpServletRequest request) {
        return board.detail(clubId, id, actors.require(request));
    }

    @PutMapping("/{id}")
    public Detail edit(@PathVariable("clubId") long clubId, @PathVariable("id") long id,
            @RequestBody Input body, HttpServletRequest request) {
        return board.save(clubId, id, actors.require(request), body);
    }

    @DeleteMapping("/{id}")
    public Map<String, Boolean> delete(@PathVariable("clubId") long clubId, @PathVariable("id") long id, HttpServletRequest request) {
        board.delete(clubId, id, actors.require(request));
        return Map.of("deleted", true);
    }

    @PostMapping("/{id}/comments")
    public Detail comment(@PathVariable("clubId") long clubId, @PathVariable("id") long id,
            @RequestBody CommentInput body, HttpServletRequest request) {
        return board.comment(clubId, id, actors.require(request), body.body);
    }

    @DeleteMapping("/{id}/comments/{commentId}")
    public Detail deleteComment(@PathVariable("clubId") long clubId, @PathVariable("id") long id,
            @PathVariable("commentId") long commentId, HttpServletRequest request) {
        return board.deleteComment(clubId, id, commentId, actors.require(request));
    }

    public static class CommentInput {
        public String body;
    }
}
