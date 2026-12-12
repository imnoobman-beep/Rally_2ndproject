package com.rally.group.dto;

public final class RecruitmentDto {
    public enum Type {
        PARTNER, GUEST, PICKUP
    }

    public final long id;
    public final String title;
    public final Type type;
    public final String startsAt;
    public final String location;
    public final int capacity;
    public final String description;

    public RecruitmentDto(long id, String title, Type type, String startsAt,
            String location, int capacity, String description) {
        this.id = id;
        this.title = title;
        this.type = type;
        this.startsAt = startsAt;
        this.location = location;
        this.capacity = capacity;
        this.description = description;
    }

    public static final class CreateRequest {
        public String title;
        public Type type;
        public String startsAt;
        public String location;
        public Integer capacity;
        public Long clubId;
        public String description;
    }
}
