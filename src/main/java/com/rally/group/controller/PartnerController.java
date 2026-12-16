package com.rally.group.controller;

import com.rally.group.service.PartnerService;
import com.rally.group.dto.PartnerHome;
import com.rally.group.dto.PartnerHome.Preference;
import com.rally.group.security.GroupActor;
import javax.servlet.http.HttpServletRequest;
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
}
