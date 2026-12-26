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

    /** Someone Bluetooth recorded nearby in both directions. The key never reveals the login ID. */
    public static class Companion {
        public String key, name, level;
        /** Korean calendar days, and the time nearby with overlapping records counted once. */
        public int days;
        public long totalMs, lastAtMs;
        public List<String> clubs = new ArrayList<>();
        /** Finished matches both played. The winner is known only for singles, because doubles teams are not stored. */
        public int matches, wins, losses;
        /** An open partner recruitment by this person that the viewer can apply to. */
        public Long recruitmentId;
    }
}
