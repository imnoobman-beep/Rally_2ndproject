package com.rally.group.dto;

import java.util.List;

public final class GroupCompetition {
    public enum Kind {
        EXCHANGE(2, 2), LEAGUE(3, 6);

        public final int minimumClubs, maximumClubs;

        Kind(int minimumClubs, int maximumClubs) {
            this.minimumClubs = minimumClubs;
            this.maximumClubs = maximumClubs;
        }
    }

    public enum State { FORMING, READY, COMPLETED, CANCELLED }
    public enum Invitation { INVITED, ACCEPTED, DECLINED }

    public static class Input {
        public Long hostClubId;
        public Kind kind;
        public String title, startsAt, venue;
    }

    public static class Header {
        public final long id, hostClubId;
        public final String title, hostName, startsAt, venue;
        public final Kind kind;
        public final State state;

        public Header(long id, long hostClubId, String title, String hostName, String startsAt, String venue,
                Kind kind, State state) {
            this.id = id;
            this.hostClubId = hostClubId;
            this.title = title;
            this.hostName = hostName;
            this.startsAt = startsAt;
            this.venue = venue;
            this.kind = kind;
            this.state = state;
        }
    }

    public static class Team {
        public final long clubId;
        public final String name;
        public final Invitation status;
        public final boolean managed;

        public Team(long clubId, String name, Invitation status, boolean managed) {
            this.clubId = clubId;
            this.name = name;
            this.status = status;
            this.managed = managed;
        }
    }

    public static class Fixture {
        public final long id, firstClubId, secondClubId;
        public final int round;
        public final Integer firstScore, secondScore;

        public Fixture(long id, long firstClubId, long secondClubId, int round, Integer firstScore, Integer secondScore) {
            this.id = id;
            this.firstClubId = firstClubId;
            this.secondClubId = secondClubId;
            this.round = round;
            this.firstScore = firstScore;
            this.secondScore = secondScore;
        }
    }

    public static class Standing {
        public final long clubId;
        public final String name;
        public int wins, losses, pointsFor, pointsAgainst;

        public Standing(long clubId, String name) {
            this.clubId = clubId;
            this.name = name;
        }

        public void record(int scored, int conceded) {
            if (scored > conceded) wins++;
            else losses++;
            pointsFor += scored;
            pointsAgainst += conceded;
        }

        public int getDifference() {
            return pointsFor - pointsAgainst;
        }
    }

    public static class Detail {
        public final Header competition;
        public final boolean manager;
        public final List<Team> clubs;
        public final List<Fixture> fixtures;
        public final List<Standing> standings;

        public Detail(Header competition, boolean manager, List<Team> clubs, List<Fixture> fixtures, List<Standing> standings) {
            this.competition = competition;
            this.manager = manager;
            this.clubs = clubs;
            this.fixtures = fixtures;
            this.standings = standings;
        }
    }
}
