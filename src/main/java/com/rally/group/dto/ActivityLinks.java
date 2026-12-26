package com.rally.group.dto;

import com.rally.match.dto.MatchDto;
import java.util.List;

/** Matches, video analyses and venue reviews that belong to a club event, a recruitment or a single match. */
public final class ActivityLinks {
    public enum Target { EVENT, RECRUITMENT, MATCH }

    private ActivityLinks() {}

    public static class View {
        /** Where the links are stored: a guest recruitment uses its club event. */
        public Target target;
        public long id;
        /** The viewer took part, so they may add matches and analyses. */
        public boolean participant, canAddMatch;
        public List<Person> people = List.of();
        public List<LinkedMatch> matches = List.of();
        public List<Analysis> analyses = List.of();
        /** The viewer's own videos that already belong to an activity. A video is linked only once. */
        public List<String> linkedVideos = List.of();
        /** Only for club events. */
        public ReviewState review;
    }

    /** A confirmed participant. The key identifies them within one activity without revealing the login ID. */
    public static class Person {
        public final String key, name, level;
        public final boolean me;
        /** Bluetooth met this person near the viewer during the activity. A hint only, never proof of a match. */
        public boolean nearby;

        public Person(String key, String name, String level, boolean me) {
            this.key = key;
            this.name = name;
            this.level = level;
            this.me = me;
        }
    }

    public static class LinkedMatch {
        public final MatchDto match;
        public final List<String> players;
        public final boolean host, player;
        /** Registered from the activity, so it can be deleted but never turned into a public match. */
        public final boolean createdHere;
        /** The event has moved to another day since the match was registered. */
        public final boolean otherDay;

        public LinkedMatch(MatchDto match, List<String> players, boolean host, boolean player,
                boolean createdHere, boolean otherDay) {
            this.match = match;
            this.players = players;
            this.host = host;
            this.player = player;
            this.createdHere = createdHere;
            this.otherDay = otherDay;
        }
    }

    public static class NewMatch {
        public String title, matchDate, matchType, venueType, locationName, locationAddress;
        public Double latitude, longitude;
        public List<String> players;
    }

    public static class Analysis {
        public long id;
        public String title, status, uploader, subject, activity;
        /** Only the uploader receives the original analysis ID. */
        public String videoId;
        public boolean mine, aboutMe, shared, subjectAgreed, canOpen;
    }

    public static class NewAnalysis {
        public String videoId;
        /** The analysed player, or null for the uploader. */
        public String subject;
    }

    public static class ReviewState {
        public boolean canWrite;
        public String reason;
        public VenueReview mine;
    }

    public static class VenueReview {
        public enum Source { MATCH, EVENT }

        public Long id;
        public Source source;
        public String author, content, createdAt;
        public int rating;
        public boolean mine;
    }

    public static class NewReview {
        public Integer rating;
        public String content;
    }

    public static class Venue {
        public List<VenueReview> reviews;
        public List<ClubDto> clubs;
        public List<RecruitmentDto> recruitments;
    }

    /** Lets a calendar hide a match that is already covered by its event or recruitment. */
    public static class MatchLink {
        public final long matchId;
        public final Long eventId, recruitmentId;

        public MatchLink(long matchId, Long eventId, Long recruitmentId) {
            this.matchId = matchId;
            this.eventId = eventId;
            this.recruitmentId = recruitmentId;
        }
    }
}
