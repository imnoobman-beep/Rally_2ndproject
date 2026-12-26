package com.rally.group.dto;

import com.rally.group.dto.ClubCommunity.CheckInStatus;
import java.util.ArrayList;
import java.util.List;

/** The viewer's own records, read from their source tables. Attendance, participation and matches stay separate. */
public final class ActivityHistory {
    public List<Club> clubs;
    public List<Event> events;
    public List<Recruitment> recruitments;
    public List<Companion> companions;
    public List<ActivityLinks.MatchLink> matches;
    public List<ActivityLinks.Analysis> analyses;
    /** Names of the lists above that could not be read. They are empty, which does not mean there are no records. */
    public List<String> unavailable = new ArrayList<>();

    public static class Club {
        public long id;
        public String name;
        public boolean owner, staff, closed;
        /** Past events the viewer had confirmed, and how many of them were checked in as present. */
        public int events, present;
    }

    public static class Event {
        public long id, clubId;
        public String clubName, title, startsAt;
        public boolean guest;
        public CheckInStatus checkIn;
    }

    public static class Recruitment {
        public long id;
        public String title, startsAt;
        public RecruitmentDto.Type type;
        public boolean owner;
        public List<String> partners;
    }

    /** Someone Bluetooth recorded nearby in both directions. */
    public static class Companion {
        public final String name;
        public final int days;
        public final long lastAtMs;

        public Companion(String name, int days, long lastAtMs) {
            this.name = name;
            this.days = days;
            this.lastAtMs = lastAtMs;
        }
    }
}
