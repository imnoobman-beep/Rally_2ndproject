package com.rally.group.dto;

import java.time.Instant;

public final class RecruitmentDto {
    public enum Type { MEMBER, GUEST, PARTNER, PICKUP }
    public enum Lifecycle { ACTIVE, CLOSED, CANCELLED, DELETED }
    public enum State { OPEN, FULL, CLOSED, EXPIRED, CANCELLED, DELETED, UNAVAILABLE }

    public final long id;
    public final Type type;
    public final String title, startsAt, deadline, location, description, author, clubName;
    public final String format, courtStatus;
    public final Integer minimum;
    public final int capacity, approved, fee, remaining;
    public final Long clubId, eventId;
    public VenueInfo venueInfo;
    @com.fasterxml.jackson.annotation.JsonIgnore public String authorActor;
    public final Lifecycle lifecycle;
    public final State state;

    public RecruitmentDto(long id, String title, Type type, String startsAt, String deadline, String location,
            int capacity, String description, String author, int approved, int fee, Long clubId, String clubName,
            Long eventId, Lifecycle lifecycle, boolean eventCancelled, boolean eventFull,
            String format, String courtStatus, Integer minimum) {
        this(id, title, type, startsAt, deadline, location, capacity, description, author, approved, fee,
                clubId, clubName, eventId, lifecycle, eventCancelled, eventFull ? 0 : null, format, courtStatus, minimum);
    }

    public RecruitmentDto(long id, String title, Type type, String startsAt, String deadline, String location,
            int capacity, String description, String author, int approved, int fee, Long clubId, String clubName,
            Long eventId, Lifecycle lifecycle, boolean eventCancelled, Integer eventRemaining,
            String format, String courtStatus, Integer minimum) {
        this.id = id;
        this.title = title;
        this.type = type;
        this.startsAt = startsAt;
        this.deadline = deadline;
        this.location = location;
        this.capacity = capacity;
        this.description = description;
        this.author = author;
        this.approved = approved;
        this.remaining = Math.max(0, Math.min(capacity - approved, eventRemaining == null ? capacity : eventRemaining));
        this.fee = fee;
        this.clubId = clubId;
        this.clubName = clubName;
        this.eventId = eventId;
        this.lifecycle = lifecycle;
        this.format = format;
        this.courtStatus = courtStatus;
        this.minimum = minimum;
        if (lifecycle == Lifecycle.DELETED) state = State.DELETED;
        else if (lifecycle == Lifecycle.CANCELLED || eventCancelled) state = State.CANCELLED;
        else if (!Instant.parse(deadline).isAfter(Instant.now())) state = State.EXPIRED;
        else if (author == null || ((type == Type.GUEST || type == Type.MEMBER) && clubId == null)
                || (type == Type.GUEST && eventId == null)) state = State.UNAVAILABLE;
        else if (remaining == 0) state = State.FULL;
        else if (lifecycle == Lifecycle.CLOSED) state = State.CLOSED;
        else state = State.OPEN;
    }

    public boolean canApprove() {
        return remaining > 0 && (state == State.OPEN || state == State.CLOSED);
    }

    public boolean isCancelled() {
        return state == State.CANCELLED || state == State.DELETED;
    }

    public static final class CreateRequest {
        public String title, startsAt, deadline, location, description, format, courtStatus;
        public Type type;
        public Integer capacity, fee, minimum;
        public Long clubId, eventId;
        public VenueInfo venueInfo;
        @com.fasterxml.jackson.annotation.JsonIgnore public boolean venueInfoProvided;
        @com.fasterxml.jackson.annotation.JsonSetter("venueInfo")
        public void setVenueInfo(VenueInfo value) { venueInfo = value; venueInfoProvided = true; }
    }
}
