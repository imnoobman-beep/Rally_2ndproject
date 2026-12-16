package com.rally.group.controller;

import com.rally.group.command.RecruitmentCommand;
import com.rally.group.security.GroupActor;
import javax.servlet.http.HttpServletRequest;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.CreateRequest;
import com.rally.group.dto.RecruitmentDto.Lifecycle;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/groups/recruitments")
public class RecruitmentController {
    private final RecruitmentCommand command;

    private final GroupActor actors;

    public RecruitmentController(RecruitmentCommand command, GroupActor actors) {
        this.actors = actors;
        this.command = command;
    }

    @GetMapping
    public List<RecruitmentDto> list() {
        return command.list();
    }

    @GetMapping("/{id}")
    public ResponseEntity<RecruitmentDto> find(@PathVariable("id") long id) {
        return ResponseEntity.of(command.find(id));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public RecruitmentDto create(@RequestBody CreateRequest request, HttpServletRequest servletRequest) {
        return command.create(request, actors.require(servletRequest));
    }

    @PutMapping("/{id}")
    public RecruitmentDto edit(@PathVariable("id") long id, @RequestBody CreateRequest body, HttpServletRequest request) {
        return command.edit(id, body, actors.require(request));
    }

    @PutMapping("/{id}/state")
    public RecruitmentDto state(@PathVariable("id") long id, @RequestBody ChangeState body, HttpServletRequest request) {
        return command.changeState(id, body.lifecycle, actors.require(request));
    }

    @DeleteMapping("/{id}")
    public RecruitmentDto delete(@PathVariable("id") long id, HttpServletRequest request) {
        return command.changeState(id, Lifecycle.DELETED, actors.require(request));
    }

    public static class ChangeState {
        public Lifecycle lifecycle;
    }

    @ExceptionHandler(IllegalArgumentException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> invalidRequest(IllegalArgumentException error) {
        return Map.of("message", error.getMessage());
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> malformedRequest() {
        return Map.of("message", "모집 글의 입력 형식을 확인해 주세요.");
    }
}
