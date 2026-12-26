package com.rally.group.proximity.dto;

import java.util.List;

public final class ClubProximity {
    private ClubProximity() { }

    /** Belongs to the account and stays until the member turns it off. */
    public static class Setting {
        public Boolean enabled;
        public Setting() { }
        public Setting(boolean enabled) { this.enabled = enabled; }
    }

    public static class TokenInput {
        public String ownToken;
        public String peerToken;
    }

    public static class ObservationInput extends TokenInput {
        public Long startedAtMs;
        public Long endedAtMs;
    }

    public static class StopInput {
        public String ownToken;
    }

    public static class Lease {
        public final String token;
        public final long issuedAtMs, expiresAtMs;
        public Lease(String token, long issuedAtMs, long expiresAtMs) {
            this.token = token;
            this.issuedAtMs = issuedAtMs;
            this.expiresAtMs = expiresAtMs;
        }
    }

    public static class Eligibility {
        public final boolean allowed;
        public final long validUntilMs;
        /** Only for an allowed member who has turned the setting on as well. */
        public Peer peer;
        public Eligibility(boolean allowed, long validUntilMs) {
            this.allowed = allowed;
            this.validUntilMs = validUntilMs;
        }
    }

    /** A nearby member with what both have already recorded together. The key matches the history. */
    public static class Peer {
        public String key, name, level;
        public int days;
        public long totalMs, lastAtMs;
    }

    public static class ObservationResult {
        public final long id;
        public final boolean matched;
        public ObservationResult(long id, boolean matched) {
            this.id = id;
            this.matched = matched;
        }
    }

    public static class Activity {
        public final long id, startedAtMs, endedAtMs;
        public final String peerKey, peerName;
        public Activity(long id, String peerKey, String peerName, long startedAtMs, long endedAtMs) {
            this.id = id;
            this.peerKey = peerKey;
            this.peerName = peerName;
            this.startedAtMs = startedAtMs;
            this.endedAtMs = endedAtMs;
        }
        public long getDurationMs() { return endedAtMs - startedAtMs; }
    }

    public static class ObservationCounts {
        public final long matched, unmatched;
        public ObservationCounts(long matched, long unmatched) {
            this.matched = matched;
            this.unmatched = unmatched;
        }
    }

    public static class DayHistory {
        public final List<Activity> records;
        public final ObservationCounts observations;
        public DayHistory(List<Activity> records, ObservationCounts observations) {
            this.records = records;
            this.observations = observations;
        }
    }
}
