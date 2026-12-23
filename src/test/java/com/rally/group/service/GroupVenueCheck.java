package com.rally.group.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.rally.group.dto.ClubDto;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.VenueInfo;
import com.rally.group.exception.GroupActionException;
import org.springframework.http.HttpStatus;

public class GroupVenueCheck {
    private static void require(boolean test) {
        if (!test) throw new AssertionError("Place check failed");
    }

    public static void main(String[] args) throws Exception {
        ObjectMapper json = new ObjectMapper();
        String snapshot = "{\"name\":\"gym\",\"address\":\"Seoul\",\"placeId\":\"42\",\"venueType\":\"gym\",\"latitude\":37.5,\"longitude\":126.95}";
        VenueInfo place = json.readValue(snapshot, VenueInfo.class);
        require(GroupInput.venue(null, "manual") == null);
        require(GroupInput.venue(place, "gym").placeId.equals("42"));
        require(place.equals(json.readValue(json.writeValueAsString(place), VenueInfo.class)));
        require(!json.readValue("{}", ClubDto.Input.class).venueInfoProvided);
        require(json.readValue("{\"venueInfo\":null}", ClubDto.Input.class).venueInfoProvided);
        require(json.readValue("{\"venueInfo\":" + snapshot + "}", RecruitmentDto.CreateRequest.class).venueInfoProvided);
        try {
            GroupInput.venue(place, "different");
            throw new AssertionError("Expected place mismatch rejection");
        } catch (GroupActionException error) {
            require(error.status == HttpStatus.BAD_REQUEST);
        }
        place.latitude = Double.NaN;
        try {
            GroupInput.venue(place, "gym");
            throw new AssertionError("Expected invalid coordinate rejection");
        } catch (GroupActionException error) {
            require(error.status == HttpStatus.BAD_REQUEST);
        }
        System.out.println("GroupVenueCheck passed");
    }
}
