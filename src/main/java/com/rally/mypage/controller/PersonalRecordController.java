package com.rally.mypage.controller;

import com.rally.mypage.command.PersonalRecordCommand;
import com.rally.mypage.dto.PersonalRecordDto;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/personal-records")
public class PersonalRecordController {
    private final PersonalRecordCommand command;

    public PersonalRecordController(PersonalRecordCommand command) {
        this.command = command;
    }

    @GetMapping
    public List<PersonalRecordDto> list() {
        return command.list();
    }
}
