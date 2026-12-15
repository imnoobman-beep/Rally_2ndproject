package com.rally.group.controller;

import com.rally.group.command.ClubCommunityCommand;
import com.rally.group.command.GroupActionException;
import com.rally.group.dto.ClubCommunity;
import com.rally.group.dto.ClubDto;
import com.rally.group.security.GroupActor;
import java.util.List;
import javax.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/clubs")
public class ClubCommunityController {
    private final ClubCommunityCommand command;
    private final GroupActor actors;

    public ClubCommunityController(ClubCommunityCommand command, GroupActor actors) {
        this.command = command;
        this.actors = actors;
    }

    @GetMapping("/mine")
    public List<ClubDto> mine(HttpServletRequest request) {
        return command.mine(actors.require(request), false);
    }

    @GetMapping("/mine/applications")
    public List<ClubDto> myApplications(HttpServletRequest request) {
        return command.mine(actors.require(request), true);
    }

    @GetMapping("/mine/events")
    public List<ClubCommunity.MyEvent> myEvents(HttpServletRequest request) {
        return command.myEvents(actors.require(request));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ClubDto create(@RequestBody ClubDto.Input body, HttpServletRequest request) {
        return command.save(null, actors.require(request), body);
    }

    @PutMapping("/{id}")
    public ClubDto edit(@PathVariable("id") long id, @RequestBody ClubDto.Input body, HttpServletRequest request) {
        return command.save(id, actors.require(request), body);
    }

    @GetMapping("/{id}/community")
    public ClubCommunity view(@PathVariable("id") long id, HttpServletRequest request) {
        return command.view(id, actors.optional(request));
    }

    @PostMapping("/{id}/memberships")
    public ClubCommunity join(@PathVariable("id") long id, HttpServletRequest request) {
        return command.join(id, actors.require(request));
    }

    @DeleteMapping("/{id}/memberships/mine")
    public ClubCommunity leave(@PathVariable("id") long id, HttpServletRequest request) {
        return command.leave(id, actors.require(request));
    }

    @PutMapping("/{id}/memberships/{memberId}")
    public ClubCommunity decide(@PathVariable("id") long id, @PathVariable("memberId") long memberId,
            @RequestBody Decision body, HttpServletRequest request) {
        if (body.approved == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "승인 또는 거절을 선택해 주세요.");
        return command.decide(id, memberId, actors.require(request), body.approved);
    }

    @PostMapping("/{id}/notices")
    public ClubCommunity notice(@PathVariable("id") long id, @RequestBody NewNotice body, HttpServletRequest request) {
        return command.addNotice(id, actors.require(request), body.title, body.body);
    }

    @PostMapping("/{id}/events")
    public ClubCommunity event(@PathVariable("id") long id, @RequestBody ClubCommunity.EventInput body, HttpServletRequest request) {
        return command.addEvent(id, actors.require(request), body);
    }

    @DeleteMapping("/{id}/events/{eventId}")
    public ClubCommunity cancelEvent(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            HttpServletRequest request) {
        return command.cancelEvent(id, eventId, actors.require(request));
    }

    @GetMapping("/{id}/events/{eventId}/check-ins")
    public List<ClubCommunity.CheckIn> checkIns(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            HttpServletRequest request) {
        return command.checkIns(id, eventId, actors.require(request));
    }

    @PutMapping("/{id}/events/{eventId}/check-ins/{participant}")
    public List<ClubCommunity.CheckIn> checkIn(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            @PathVariable("participant") String participant, @RequestBody CheckIn body, HttpServletRequest request) {
        return command.checkIn(id, eventId, actors.require(request), participant, body.status);
    }

    public static class CheckIn {
        public ClubCommunity.CheckInStatus status;
    }

    @PutMapping("/{id}/events/{eventId}/attendance")
    public ClubCommunity attend(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            @RequestBody Attendance body, HttpServletRequest request) {
        if (body.attending == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "참석 여부를 입력해 주세요.");
        return command.attend(id, eventId, actors.require(request), body.attending);
    }

    public static class Decision {
        public Boolean approved;
    }

    public static class NewNotice {
        public String title, body;
    }

    public static class Attendance {
        public Boolean attending;
    }
}
