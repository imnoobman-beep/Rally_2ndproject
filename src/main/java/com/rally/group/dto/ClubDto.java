package com.rally.group.dto;

import java.util.List;

public final class ClubDto {
    public final long id;
    public final String name;
    public final String region;
    public final String venue;
    public final String schedule;
    public final String description;

    public ClubDto(long id, String name, String region, String venue, String schedule, String description) {
        this.id = id;
        this.name = name;
        this.region = region;
        this.venue = venue;
        this.schedule = schedule;
        this.description = description;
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
