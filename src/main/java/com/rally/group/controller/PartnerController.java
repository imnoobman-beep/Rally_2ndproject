package com.rally.group.controller;

import com.rally.group.service.PartnerService;
import com.rally.group.dto.PartnerHome;
import com.rally.group.dto.PartnerHome.Preference;
import com.rally.group.exception.GroupActionException;
import com.rally.group.security.GroupActor;
import java.util.Map;
import javax.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/groups/partners")
public class PartnerController {
    private final PartnerService partners;
    private final GroupActor actors;

    public PartnerController(PartnerService partners, GroupActor actors) {
        this.partners = partners;
        this.actors = actors;
    }

    @GetMapping
    public PartnerHome view(HttpServletRequest request) {
        return partners.view(actors.require(request));
    }

    @PutMapping("/preference")
    public PartnerHome save(@RequestBody Preference input, HttpServletRequest request) {
        return partners.save(actors.require(request), input);
    }

    @PostMapping("/matches/{previousId}/invite")
    public Map<String, Boolean> invite(@PathVariable("previousId") long previousId, @RequestBody Invitation input,
            HttpServletRequest request) {
        if (input.recruitmentId == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "새 파트너 모집을 선택해 주세요.");
        partners.invite(actors.require(request), previousId, input.recruitmentId);
        return Map.of("ok", true);
    }

    @PostMapping("/companions/{key}/invite")
    public Map<String, Boolean> inviteCompanion(@PathVariable("key") String key, @RequestBody Invitation input,
            HttpServletRequest request) {
        if (input.recruitmentId == null) throw new GroupActionException(HttpStatus.BAD_REQUEST, "새 파트너 모집을 선택해 주세요.");
        partners.inviteCompanion(actors.require(request), key, input.recruitmentId);
        return Map.of("ok", true);
    }

    public static class Invitation {
        public Long recruitmentId;
    }
}
