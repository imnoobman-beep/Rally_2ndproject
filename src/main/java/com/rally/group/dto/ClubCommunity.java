package com.rally.group.dto;

import java.util.List;

public final class ClubCommunity {
    public enum Membership { NONE, PENDING, MEMBER, REJECTED, OWNER }

    public final boolean signedIn;
    public final Membership membership;
    public final List<MemberRequest> requests;
    public final List<Notice> notices;
    public final List<Event> events;

    public ClubCommunity(boolean signedIn, Membership membership, List<MemberRequest> requests,
            List<Notice> notices, List<Event> events) {
        this.signedIn = signedIn;
        this.membership = membership;
        this.requests = requests;
        this.notices = notices;
        this.events = events;
    }

    public static class MemberRequest {
        public final long id;
        public final String name;

        public MemberRequest(long id, String name) {
            this.id = id;
            this.name = name;
        }
    }

    public static class Notice {
        public final long id;
        public final String title;
        public final String body;

        public Notice(long id, String title, String body) {
            this.id = id;
            this.title = title;
            this.body = body;
        }
    }

    public static class Event {
        public final long id;
        public final String title;
        public final String startsAt;
        public final String venue;
        public final int attendees;
        public final boolean attending;

        public Event(long id, String title, String startsAt, String venue, int attendees, boolean attending) {
            this.id = id;
            this.title = title;
            this.startsAt = startsAt;
            this.venue = venue;
            this.attendees = attendees;
            this.attending = attending;
        }
    }
}
