package com.rally.mypage.controller;

import com.rally.mypage.command.ProfileCommand;
import com.rally.mypage.dto.ProfileDto;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/profiles")
public class ProfileController {
    private final ProfileCommand command;

    public ProfileController(ProfileCommand command) {
        this.command = command;
    }

    @GetMapping
    public List<ProfileDto> list() {
        return command.list();
    }
}
