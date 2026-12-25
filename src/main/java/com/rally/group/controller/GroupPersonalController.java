package com.rally.group.controller;

import com.rally.group.service.GroupPersonalService;
import com.rally.group.dao.GroupFavoriteDao.Target;
import com.rally.group.dto.GroupPersonal.*;
import com.rally.group.security.GroupActor;
import java.util.List;
import java.util.Map;
import javax.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/mine")
public class GroupPersonalController {
    private final GroupPersonalService personal;
    private final GroupActor actors;

    public GroupPersonalController(GroupPersonalService personal, GroupActor actors) {
        this.personal = personal;
        this.actors = actors;
    }

    @GetMapping("/favorites")
    public Favorites favorites(HttpServletRequest request) {
        return personal.favorites(actors.require(request));
    }

    @GetMapping("/favorites/{target}/{id}")
    public Map<String, Boolean> favorite(@PathVariable("target") Target target, @PathVariable("id") long id,
            HttpServletRequest request) {
        String actor = actors.optional(request);
        return Map.of("signedIn", actor != null, "saved", actor != null && personal.favorite(actor, target, id));
    }

    @PutMapping("/favorites/{target}/{id}")
    public Map<String, Boolean> save(@PathVariable("target") Target target, @PathVariable("id") long id,
            @RequestBody FavoriteInput input, HttpServletRequest request) {
        return Map.of("signedIn", true, "saved", personal.save(actors.require(request), target, id, input.saved));
    }

    @GetMapping("/alerts")
    public List<Alert> inbox(@RequestParam(name = "before", required = false) Long before, HttpServletRequest request) {
        return personal.inbox(actors.require(request), before);
    }

    @GetMapping("/alerts/unread")
    public Map<String, Integer> unread(HttpServletRequest request) {
        return Map.of("count", personal.unread(actors.require(request)));
    }

    @PutMapping("/alerts/{id}/read")
    public Map<String, Boolean> read(@PathVariable("id") long id, HttpServletRequest request) {
        personal.read(actors.require(request), id);
        return Map.of("read", true);
    }

    @PutMapping("/alerts/read")
    public Map<String, Boolean> readAll(HttpServletRequest request) {
        personal.read(actors.require(request), null);
        return Map.of("read", true);
    }

    public static class FavoriteInput {
        public Boolean saved;
    }
}
