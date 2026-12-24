package com.rally.group.controller;

import com.rally.group.exception.GroupActionException;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice(basePackageClasses = GroupActionAdvice.class)
public class GroupActionAdvice {
    @ExceptionHandler({org.springframework.http.converter.HttpMessageNotReadableException.class,
            org.springframework.web.method.annotation.MethodArgumentTypeMismatchException.class,
            org.springframework.web.bind.MissingServletRequestParameterException.class})
    public ResponseEntity<Map<String, String>> invalidInput(Exception error) {
        return ResponseEntity.badRequest().body(Map.of("message", "요청 형식 또는 입력 값을 확인해 주세요."));
    }

    @ExceptionHandler(GroupActionException.class)
    public ResponseEntity<Map<String, String>> actionError(GroupActionException error) {
        return ResponseEntity.status(error.status).body(Map.of("message", error.getMessage()));
    }
}
