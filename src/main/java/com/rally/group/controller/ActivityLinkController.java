package com.rally.group.controller;

import com.fasterxml.jackson.databind.JsonNode;
import com.rally.group.dto.ActivityHistory;
import com.rally.group.dto.ActivityLinks.*;
import com.rally.group.dto.JointActivity;
import com.rally.group.dto.VenueInfo;
import com.rally.group.security.GroupActor;
import com.rally.group.service.ActivityHistoryService;
import com.rally.group.service.ActivityLinkService;
import com.rally.group.service.JointActivityService;
import com.rally.group.service.VenuePlaceService;
import com.rally.match.dto.MatchDto;
import java.util.List;
import java.util.Map;
import javax.servlet.http.HttpServletRequest;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups")
public class ActivityLinkController {
    private final ActivityLinkService links;
    private final ActivityHistoryService history;
    private final VenuePlaceService venues;
    private final JointActivityService joint;
    private final GroupActor actors;

    public ActivityLinkController(ActivityLinkService links, ActivityHistoryService history,
            VenuePlaceService venues, JointActivityService joint, GroupActor actors) {
        this.links = links;
        this.history = history;
        this.venues = venues;
        this.joint = joint;
        this.actors = actors;
    }

    @GetMapping("/activities/{target}/{id}")
    public View view(@PathVariable("target") Target target, @PathVariable("id") long id, HttpServletRequest request) {
        return links.view(target, id, actors.require(request));
    }

    @PostMapping("/activities/{target}/{id}/matches")
    public View addMatch(@PathVariable("target") Target target, @PathVariable("id") long id,
            @RequestBody NewMatch input, HttpServletRequest request) {
        return links.addMatch(target, id, actors.require(request), input);
    }

    @GetMapping("/activities/{target}/{id}/linkable-matches")
    public List<MatchDto> linkable(@PathVariable("target") Target target, @PathVariable("id") long id,
            HttpServletRequest request) {
        return links.linkable(target, id, actors.require(request));
    }

    @PutMapping("/activities/{target}/{id}/matches/{matchId}")
    public View linkMatch(@PathVariable("target") Target target, @PathVariable("id") long id,
            @PathVariable("matchId") long matchId, HttpServletRequest request) {
        return links.linkMatch(target, id, actors.require(request), matchId);
    }

    @DeleteMapping("/matches/{matchId}/link")
    public Map<String, Boolean> unlinkMatch(@PathVariable("matchId") long matchId, HttpServletRequest request) {
        links.unlinkMatch(matchId, actors.require(request));
        return Map.of("ok", true);
    }

    @DeleteMapping("/matches/{matchId}/participation")
    public Map<String, Boolean> leaveMatch(@PathVariable("matchId") long matchId, HttpServletRequest request) {
        links.leaveMatch(matchId, actors.require(request));
        return Map.of("ok", true);
    }

    @PostMapping("/activities/{target}/{id}/analyses")
    public View addAnalysis(@PathVariable("target") Target target, @PathVariable("id") long id,
            @RequestBody NewAnalysis input, HttpServletRequest request) {
        return links.addAnalysis(target, id, actors.require(request), input);
    }

    @PutMapping("/analysis-links/{linkId}/sharing")
    public Map<String, Boolean> share(@PathVariable("linkId") long linkId, @RequestBody Choice input,
            HttpServletRequest request) {
        links.shareAnalysis(linkId, actors.require(request), input.value);
        return Map.of("ok", true);
    }

    @PutMapping("/analysis-links/{linkId}/agreement")
    public Map<String, Boolean> agree(@PathVariable("linkId") long linkId, @RequestBody Choice input,
            HttpServletRequest request) {
        links.agreeAnalysis(linkId, actors.require(request), input.value);
        return Map.of("ok", true);
    }

    @DeleteMapping("/analysis-links/{linkId}")
    public Map<String, Boolean> removeAnalysis(@PathVariable("linkId") long linkId, HttpServletRequest request) {
        links.removeAnalysis(linkId, actors.require(request));
        return Map.of("ok", true);
    }

    @GetMapping("/analysis-links/{linkId}/result")
    public ResponseEntity<JsonNode> result(@PathVariable("linkId") long linkId, HttpServletRequest request) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(links.result(linkId, actors.require(request)));
    }

    @PostMapping("/activities/EVENT/{id}/venue-review")
    public View addReview(@PathVariable("id") long id, @RequestBody NewReview input, HttpServletRequest request) {
        return links.addReview(id, actors.require(request), input);
    }

    @DeleteMapping("/venue-reviews/{id}")
    public Map<String, Boolean> deleteReview(@PathVariable("id") long id, HttpServletRequest request) {
        links.deleteReview(id, actors.require(request));
        return Map.of("ok", true);
    }

    @GetMapping("/activities/EVENT/{id}/nearby-participants")
    public List<String> nearby(@PathVariable("id") long id, HttpServletRequest request) {
        return links.nearbyParticipants(id, actors.require(request));
    }

    @GetMapping("/activities/EVENT/{id}/joint-records")
    public List<JointActivity.Person> eventRecords(@PathVariable("id") long id, HttpServletRequest request) {
        return links.eventRecords(id, actors.require(request));
    }

    @GetMapping("/mine/joint-activity")
    public JointActivity joint(@RequestParam(name = "clubId", required = false) Long clubId, HttpServletRequest request) {
        return joint.view(actors.require(request), clubId);
    }

    @GetMapping("/mine/match-links")
    public List<MatchLink> myMatches(HttpServletRequest request) {
        return links.myMatches(actors.require(request));
    }

    @GetMapping("/mine/history")
    public ActivityHistory history(HttpServletRequest request) {
        return history.view(actors.require(request));
    }

    /** Public: reviews, open clubs and open recruitments of one place. */
    @GetMapping("/venues")
    public Venue venue(@RequestParam("name") String name,
            @RequestParam(name = "address", required = false) String address,
            @RequestParam(name = "placeId", required = false) String placeId,
            @RequestParam(name = "latitude", required = false) Double latitude,
            @RequestParam(name = "longitude", required = false) Double longitude, HttpServletRequest request) {
        VenueInfo place = new VenueInfo();
        place.name = name;
        place.address = address;
        place.placeId = placeId;
        place.latitude = latitude;
        place.longitude = longitude;
        return venues.find(place, actors.optional(request));
    }

    public static class Choice {
        public Boolean value;
    }
}
