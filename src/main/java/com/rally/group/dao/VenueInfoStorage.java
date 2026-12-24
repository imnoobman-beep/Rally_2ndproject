package com.rally.group.dao;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.group.dto.VenueInfo;

final class VenueInfoStorage {
    private static final ObjectMapper JSON = new ObjectMapper();
    private VenueInfoStorage() {}

    static String write(VenueInfo value) {
        if (value == null) return null;
        try {
            return JSON.writeValueAsString(value);
        } catch (JsonProcessingException error) {
            throw new IllegalStateException("Unable to encode place snapshot", error);
        }
    }

    static VenueInfo read(String value) {
        if (value == null) return null;
        try {
            return JSON.readValue(value, VenueInfo.class);
        } catch (JsonProcessingException error) {
            throw new IllegalStateException("Unable to decode place snapshot", error);
        }
    }
}
