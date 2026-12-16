package com.rally.group.controller;

import com.rally.group.exception.GroupActionException;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice(basePackageClasses = GroupActionAdvice.class)
public class GroupActionAdvice {
    @ExceptionHandler(GroupActionException.class)
    public ResponseEntity<Map<String, String>> actionError(GroupActionException error) {
        return ResponseEntity.status(error.status).body(Map.of("message", error.getMessage()));
    }
}
