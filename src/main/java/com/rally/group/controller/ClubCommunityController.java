package com.rally.group.controller;

import com.rally.group.service.ClubCommunityService;
import com.rally.group.exception.GroupActionException;
import com.rally.group.dto.ClubCommunity;
import com.rally.group.dto.ClubDto;
import com.rally.group.dto.RecruitmentActivity;
import com.rally.group.security.GroupActor;
import java.util.List;
import javax.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/clubs")
public class ClubCommunityController {
    private final ClubCommunityService service;
    private final GroupActor actors;

    public ClubCommunityController(ClubCommunityService service, GroupActor actors) {
        this.service = service;
        this.actors = actors;
    }

    @GetMapping("/mine")
    public List<ClubDto> mine(HttpServletRequest request) {
        return service.mine(actors.require(request), false);
    }

    @GetMapping("/mine/applications")
    public List<ClubDto> myApplications(HttpServletRequest request) {
        return service.mine(actors.require(request), true);
    }

    @GetMapping("/mine/events")
    public List<ClubCommunity.MyEvent> myEvents(HttpServletRequest request) {
        return service.myEvents(actors.require(request));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ClubDto create(@RequestBody ClubDto.Input body, HttpServletRequest request) {
        return service.save(null, actors.require(request), body);
    }

    @PutMapping("/{id}")
    public ClubDto edit(@PathVariable("id") long id, @RequestBody ClubDto.Input body, HttpServletRequest request) {
        return service.save(id, actors.require(request), body);
    }

    @GetMapping("/{id}/community")
    public ClubCommunity view(@PathVariable("id") long id, HttpServletRequest request) {
        return service.view(id, actors.optional(request));
    }

    @PostMapping("/{id}/memberships")
    public ClubCommunity join(@PathVariable("id") long id,
            @RequestBody(required = false) RecruitmentActivity.Input input, HttpServletRequest request) {
        return service.join(id, actors.require(request), input == null ? null : input.message);
    }

    @DeleteMapping("/{id}/memberships/mine")
    public ClubCommunity leave(@PathVariable("id") long id, HttpServletRequest request) {
        return service.leave(id, actors.require(request));
    }

    @DeleteMapping("/{id}/memberships/{memberId}")
    public ClubCommunity removeMember(@PathVariable("id") long id, @PathVariable("memberId") long memberId,
            HttpServletRequest request) {
        return service.removeMember(id, memberId, actors.require(request));
    }

    @PutMapping("/{id}/memberships/{memberId}")
    public ClubCommunity decide(@PathVariable("id") long id, @PathVariable("memberId") long memberId,
            @RequestBody Decision body, HttpServletRequest request) {
        if (body.approved == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "승인 또는 거절을 선택해 주세요.");
        return service.decide(id, memberId, actors.require(request), body.approved);
    }

    @PostMapping("/{id}/notices")
    public ClubCommunity notice(@PathVariable("id") long id, @RequestBody NewNotice body, HttpServletRequest request) {
        return service.addNotice(id, actors.require(request), body.title, body.body);
    }

    @PutMapping("/{id}/notices/{noticeId}")
    public ClubCommunity editNotice(@PathVariable("id") long id, @PathVariable("noticeId") long noticeId,
            @RequestBody NewNotice body, HttpServletRequest request) {
        return service.editNotice(id, noticeId, actors.require(request), body.title, body.body);
    }

    @DeleteMapping("/{id}/notices/{noticeId}")
    public ClubCommunity deleteNotice(@PathVariable("id") long id, @PathVariable("noticeId") long noticeId,
            HttpServletRequest request) {
        return service.deleteNotice(id, noticeId, actors.require(request));
    }

    @PutMapping("/{id}/owner")
    public ClubCommunity handOver(@PathVariable("id") long id, @RequestBody NewOwner body, HttpServletRequest request) {
        if (body.memberId == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "새 운영자를 선택해 주세요.");
        return service.handOver(id, body.memberId, actors.require(request));
    }

    @DeleteMapping("/{id}")
    public ClubCommunity close(@PathVariable("id") long id, HttpServletRequest request) {
        return service.close(id, actors.require(request));
    }

    public static class NewOwner {
        public Long memberId;
    }

    @PostMapping("/{id}/events")
    public ClubCommunity event(@PathVariable("id") long id, @RequestBody ClubCommunity.EventInput body, HttpServletRequest request) {
        return service.addEvent(id, actors.require(request), body);
    }

    @PutMapping("/{id}/events/{eventId}")
    public ClubCommunity editEvent(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            @RequestBody ClubCommunity.EventInput body, HttpServletRequest request) {
        return service.editEvent(id, eventId, actors.require(request), body);
    }

    @DeleteMapping("/{id}/events/{eventId}")
    public ClubCommunity cancelEvent(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            HttpServletRequest request) {
        return service.cancelEvent(id, eventId, actors.require(request));
    }

    @GetMapping("/{id}/events/{eventId}/check-ins")
    public List<ClubCommunity.CheckIn> checkIns(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            HttpServletRequest request) {
        return service.checkIns(id, eventId, actors.require(request));
    }

    @PutMapping("/{id}/events/{eventId}/check-ins/{participant}")
    public List<ClubCommunity.CheckIn> checkIn(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            @PathVariable("participant") String participant, @RequestBody CheckIn body, HttpServletRequest request) {
        return service.checkIn(id, eventId, actors.require(request), participant, body.status);
    }

    public static class CheckIn {
        public ClubCommunity.CheckInStatus status;
    }

    @PutMapping("/{id}/events/{eventId}/attendance")
    public ClubCommunity attend(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            @RequestBody Attendance body, HttpServletRequest request) {
        if (body.attending == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "참석 여부를 입력해 주세요.");
        return service.attend(id, eventId, actors.require(request), body.attending);
    }

    @PutMapping("/{id}/events/{eventId}/waitlist")
    public ClubCommunity waitFor(@PathVariable("id") long id, @PathVariable("eventId") long eventId,
            @RequestBody Waiting body, HttpServletRequest request) {
        if (body.waiting == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "대기 여부를 입력해 주세요.");
        return service.waitFor(id, eventId, actors.require(request), body.waiting);
    }

    @PutMapping("/{id}/memberships/{memberId}/staff")
    public ClubCommunity appoint(@PathVariable("id") long id, @PathVariable("memberId") long memberId,
            @RequestBody Appointment body, HttpServletRequest request) {
        if (body.staff == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "운영진 지정 여부를 입력해 주세요.");
        return service.appoint(id, memberId, actors.require(request), body.staff);
    }

    public static class Waiting {
        public Boolean waiting;
    }

    public static class Appointment {
        public Boolean staff;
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
