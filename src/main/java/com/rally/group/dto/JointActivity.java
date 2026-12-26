package com.rally.group.dto;

import java.util.ArrayList;
import java.util.List;

/** Joint exercise that Bluetooth recorded in both directions, next to the records it may belong to. */
public final class JointActivity {
    public List<ActivityHistory.Companion> companions = List.of();
    /** Korean calendar days with any joint exercise, however many clubs or people there were. */
    public int days;
    /** Exercises: one per day, and one per club and day for older records made in a club. This and the other totals cover every record, not only the listed sessions. */
    public int count;
    /** Time with anyone nearby. Overlapping people and records are counted once. */
    public long totalMs;
    /** Different matches played with someone recorded nearby. */
    public int matches;
    /** The latest exercises, newest first. */
    public List<Session> sessions = List.of();
    /** Names of the parts that could not be read. An empty list then does not mean there are no records. */
    public List<String> unavailable = new ArrayList<>();

    public static class Session {
        public long startedAtMs, endedAtMs;
        /** The club looked at, or the one an older record was made in. Null for a record of the account. */
        public Long clubId;
        /** Time with anyone nearby, counted once however many people were there. */
        public long totalMs;
        public String clubName;
        public List<Person> people = new ArrayList<>();
        public List<Event> events = new ArrayList<>();
        public List<Match> matches = new ArrayList<>();
        public List<ActivityLinks.Analysis> analyses = new ArrayList<>();
        public List<Video> videos = new ArrayList<>();
    }

    public static class Person {
        public String key, name, level;
        public long totalMs, startedAtMs, endedAtMs;
        /** Never recorded together before this day. */
        public boolean first;
        /** Only for an event: confirmed for it. */
        public boolean participant;
    }

    public static class Event {
        public long id, clubId;
        public String title, clubName;
        public boolean attending;
    }

    /** A match the viewer played with someone recorded nearby. Until it is linked this is only a suggestion. */
    public static class Match {
        public long id;
        public String title, matchDate, matchType;
        public boolean linked, finished;
        public Long eventId, recruitmentId;
        /** Players who were also recorded nearby. Candidates for the people in a video, never proof. */
        public List<String> nearbyPlayers = new ArrayList<>();
    }

    /** The viewer's own unlinked video. Only its upload time is known, not when it was filmed. */
    public static class Video {
        public String videoId, title, status, uploadedAt;
    }
}
