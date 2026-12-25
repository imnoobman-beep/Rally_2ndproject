package com.rally.group.service;

import com.rally.group.exception.GroupActionException;
import com.rally.group.dto.VenueInfo;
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

    static String applicationMessage(String value) {
        String message = text(value, "신청 메시지", 200, false);
        return message.isEmpty() ? null : message;
    }

    static VenueInfo venue(VenueInfo info, String name) {
        if (info == null) return null;
        info.name = text(info.name, "장소명", 120, true);
        if (!name.equals(info.name)) throw invalid("선택한 장소와 장소명이 일치하지 않습니다.");
        info.placeId = text(info.placeId, "장소 ID", 100, false);
        info.address = text(info.address, "주소", 300, true);
        info.venueType = text(info.venueType, "시설 유형", 30, false);
        if (info.latitude == null || info.longitude == null ||
                !Double.isFinite(info.latitude) || !Double.isFinite(info.longitude) ||
                Math.abs(info.latitude) > 90 || Math.abs(info.longitude) > 180 ||
                (info.latitude == 0 && info.longitude == 0)) {
            throw invalid("장소 좌표를 확인해 주세요.");
        }
        return info;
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
