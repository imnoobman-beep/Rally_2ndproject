package com.rally.group.dto;

import java.util.List;

public final class ClubDto {
    public final long id;
    public final String name, region, venue, schedule, description, activityPeriod, joinTerms, nextEventAt;
    public final int weekdayMask, memberCount;
    public final Integer monthlyFee;
    public final boolean recruiting;
    public VenueInfo venueInfo;
    public boolean closed;
    public final ClubCommunity.Membership membership;

    public ClubDto(long id, String name, String region, String venue, String schedule, String description,
            int weekdayMask, String activityPeriod, Integer monthlyFee, String joinTerms, int memberCount,
            boolean recruiting, ClubCommunity.Membership membership, String nextEventAt) {
        this.id = id;
        this.name = name;
        this.region = region;
        this.venue = venue;
        this.schedule = schedule;
        this.description = description;
        this.weekdayMask = weekdayMask;
        this.activityPeriod = activityPeriod;
        this.monthlyFee = monthlyFee;
        this.joinTerms = joinTerms;
        this.memberCount = memberCount;
        this.recruiting = recruiting;
        this.membership = membership;
        this.nextEventAt = nextEventAt;
    }

    public static final class Input {
        public String name, region, venue, schedule, description, activityPeriod, joinTerms;
        public Integer weekdayMask, monthlyFee;
        public VenueInfo venueInfo;
        @com.fasterxml.jackson.annotation.JsonIgnore public boolean venueInfoProvided;
        @com.fasterxml.jackson.annotation.JsonSetter("venueInfo")
        public void setVenueInfo(VenueInfo value) { venueInfo = value; venueInfoProvided = true; }
    }

    public static final class Detail {
        public final ClubDto club;
        public final boolean manager;
        public final List<RecruitmentDto> recruitments;

        public Detail(ClubDto club, boolean manager, List<RecruitmentDto> recruitments) {
            this.club = club;
            this.manager = manager;
            this.recruitments = recruitments;
        }
    }
}
