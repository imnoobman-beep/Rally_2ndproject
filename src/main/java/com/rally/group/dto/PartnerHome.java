package com.rally.group.dto;

import java.util.List;

public final class PartnerHome {
    public final Preference preference;
    public final List<Suggestion> suggestions;
    public final List<Match> matches;
    /** Members Bluetooth recorded nearby, the most frequent and recent first. */
    public final List<ActivityHistory.Companion> companions;

    public PartnerHome(Preference preference, List<Suggestion> suggestions, List<Match> matches,
            List<ActivityHistory.Companion> companions) {
        this.preference = preference;
        this.suggestions = suggestions;
        this.matches = matches;
        this.companions = companions;
    }

    public static class Preference {
        public String location, format, period;

        public Preference() {}

        public Preference(String location, String format, String period) {
            this.location = location;
            this.format = format;
            this.period = period;
        }
    }

    public static class Suggestion {
        public final RecruitmentDto post;
        public final List<String> reasons;

        public Suggestion(RecruitmentDto post, List<String> reasons) {
            this.post = post;
            this.reasons = reasons;
        }
    }

    public static class Match {
        public final RecruitmentDto post;
        public final String partner;
        @com.fasterxml.jackson.annotation.JsonIgnore public String partnerActor;
        /** Korean calendar days Bluetooth recorded both partners near each other. */
        public int daysTogether;
        /** Level, joint exercise and shared matches of the partner. */
        public ActivityHistory.Companion record;

        public Match(RecruitmentDto post, String partner) {
            this.post = post;
            this.partner = partner;
        }
    }
}
