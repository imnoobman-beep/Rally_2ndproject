package com.rally.group.exception;

import org.springframework.http.HttpStatus;

public class GroupActionException extends RuntimeException {
    public final HttpStatus status;

    public GroupActionException(HttpStatus status, String message) {
        super(message);
        this.status = status;
    }
}
