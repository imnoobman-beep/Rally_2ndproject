package com.rally.group.dto;

import java.util.List;

public final class ClubCommunity {
    public enum Membership { NONE, PENDING, MEMBER, REJECTED, CANCELLED, OWNER }
    public enum EventType { REGULAR, CASUAL, TOURNAMENT, EXCHANGE }
    public enum CheckInStatus { UNMARKED, PRESENT, ABSENT }

    public static class CheckIn {
        public final String key, name;
        public final CheckInStatus status;

        public CheckIn(String key, String name, CheckInStatus status) {
            this.key = key;
            this.name = name;
            this.status = status;
        }
    }

    public final boolean signedIn;
    public boolean closed;
    /** The viewer helps the owner run the club. */
    public boolean staff;
    public final Membership membership;
    public final List<MemberRequest> requests;
    public final List<String> members;
    public List<MemberProfile> memberProfiles = List.of();
    public static class MemberProfile {
        public final String name;
        public final boolean owner;
        public final Long id;
        public boolean staff;
        public String level;
        public MemberProfile(String name, boolean owner) {
            this(name, owner, null);
        }
        public MemberProfile(String name, boolean owner, Long id) {
            this.id = id;
            this.name = name;
            this.owner = owner;
        }
    }
    public final List<Notice> notices;
    public final List<Event> events;

    public ClubCommunity(boolean signedIn, Membership membership, List<MemberRequest> requests,
            List<String> members, List<Notice> notices, List<Event> events) {
        this.signedIn = signedIn;
        this.membership = membership;
        this.requests = requests;
        this.members = members;
        this.notices = notices;
        this.events = events;
    }

    public static class MemberRequest {
        public final long id;
        public final String name, message;
        public String level;

        public MemberRequest(long id, String name, String message) {
            this.message = message;
            this.id = id;
            this.name = name;
        }
    }

    public static class Notice {
        public final long id;
        public final String title, body, createdAt, editedAt;

        public Notice(long id, String title, String body, String createdAt, String editedAt) {
            this.createdAt = createdAt;
            this.editedAt = editedAt;
            this.id = id;
            this.title = title;
            this.body = body;
        }
    }

    public static class EventInput {
        public String title, startsAt, endsAt, venue, deadline;
        public EventType type;
        public Integer capacity, fee, repeatCount, repeatEveryWeeks;
        public VenueInfo venueInfo;
    }

    public static class Event {
        public final long id;
        public final String title, startsAt, deadline, venue;
        public VenueInfo venueInfo;
        public String endsAt;
        /** Everyone waiting for a place, and the viewer's turn starting at 1 (0 when not waiting). */
        public int waitlist, waitingPosition;
        public final EventType type;
        public final Integer capacity;
        public final int attendees, fee;
        public final boolean attending, guest, cancelled;
        public final Long guestRecruitmentId;
        public final List<String> participants;

        public Event(long id, String title, String startsAt, String deadline, String venue, EventType type,
                Integer capacity, int attendees, int fee, boolean attending, boolean guest, boolean cancelled,
                Long guestRecruitmentId, List<String> participants) {
            this.id = id;
            this.title = title;
            this.startsAt = startsAt;
            this.deadline = deadline;
            this.venue = venue;
            this.type = type;
            this.capacity = capacity;
            this.attendees = attendees;
            this.fee = fee;
            this.attending = attending;
            this.guest = guest;
            this.cancelled = cancelled;
            this.guestRecruitmentId = guestRecruitmentId;
            this.participants = participants;
        }
    }

    public static class MyEvent {
        public final long clubId;
        public final String clubName;
        public final Event event;

        public MyEvent(long clubId, String clubName, Event event) {
            this.clubId = clubId;
            this.clubName = clubName;
            this.event = event;
        }
    }
}
