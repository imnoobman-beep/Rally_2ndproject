package com.rally.group.service;

import com.rally.group.exception.GroupActionException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoUnit;
import org.springframework.http.HttpStatus;

final class GroupInput {
    private GroupInput() {}

    static String text(String value, String label, int limit, boolean required) {
        String cleaned = value == null ? "" : value.strip();
        if ((required && cleaned.isEmpty()) || cleaned.length() > limit) {
            throw invalid(label + " 입력을 확인해 주세요. 최대 " + limit + "자입니다.");
        }
        return cleaned;
    }

    static int number(Integer value, int min, int max, String label) {
        if (value == null || value < min || value > max) {
            throw invalid(label + "은(는) " + min + "부터 " + max + "까지 입력할 수 있습니다.");
        }
        return value;
    }

    static Instant future(String value, String label) {
        if (value != null) {
            try {
                Instant time = OffsetDateTime.parse(value).toInstant().truncatedTo(ChronoUnit.MILLIS);
                if (time.isAfter(Instant.now()) && !time.isAfter(Instant.parse("9999-12-31T23:59:59.999Z"))) {
                    return time;
                }
            } catch (DateTimeParseException ignored) {
                // Report the same field error for invalid values and formats.
            }
        }
        throw invalid(label + "에 시간대가 포함된 미래 일시를 입력해 주세요.");
    }

    static GroupActionException invalid(String message) {
        return new GroupActionException(HttpStatus.BAD_REQUEST, message);
    }

    static GroupActionException conflict(String message) {
        return new GroupActionException(HttpStatus.CONFLICT, message);
    }

    static GroupActionException missing(String message) {
        return new GroupActionException(HttpStatus.NOT_FOUND, message);
    }

    static GroupActionException forbidden(String message) {
        return new GroupActionException(HttpStatus.FORBIDDEN, message);
    }
}
