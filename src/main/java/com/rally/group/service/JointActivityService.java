package com.rally.group.service;

import com.rally.group.dao.ActivityLinkDao;
import com.rally.group.dao.ActivityLinkDao.AnalysisRow;
import com.rally.group.dao.JointActivityDao;
import com.rally.group.dao.JointActivityDao.ClubEvent;
import com.rally.group.dao.JointActivityDao.OwnVideo;
import com.rally.group.dao.JointActivityDao.PlayedMatch;
import com.rally.group.dto.ActivityHistory.Companion;
import com.rally.group.dto.ActivityLinks.Analysis;
import com.rally.group.dto.JointActivity;
import com.rally.group.dto.JointActivity.*;
import com.rally.group.proximity.dao.ClubProximityDao;
import com.rally.group.proximity.dao.ClubProximityDao.JointRow;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.function.Supplier;
import java.util.logging.Level;
import java.util.logging.Logger;
import java.util.stream.Collectors;
import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;
import static com.rally.group.service.MatchLinkService.*;

/** Puts Bluetooth records next to events, matches and videos. Proximity suggests and never confirms. */
@Service
public class JointActivityService {
    private static final Logger LOG = Logger.getLogger(JointActivityService.class.getName());
    /** Only the list is limited. Every total is taken from all records. */
    private static final int MAX_SESSIONS = 100;
    /** A video is suggested for the last joint exercise with a match or event this long before its upload. */
    private static final Duration UPLOAD_WINDOW = Duration.ofDays(3);
    private final ClubProximityDao proximity;
    private final JointActivityDao dao;
    private final ActivityLinkDao links;
    private final ActivityLinkService activities;

    public JointActivityService(ClubProximityDao proximity, JointActivityDao dao, ActivityLinkDao links,
            ActivityLinkService activities) {
        this.proximity = proximity;
        this.dao = dao;
        this.links = links;
        this.activities = activities;
    }

    public JointActivity view(String actor, Long clubId) {
        JointActivity view = new JointActivity();
        List<JointRow> all = proximity.joint(actor);
        List<JointRow> rows = clubId == null ? all
                : all.stream().filter(row -> row.clubId == clubId).collect(Collectors.toList());
        if (rows.isEmpty()) return view;
        List<PlayedMatch> matches = read(view, "matches", () -> dao.matches(actor));
        Map<String, Companion> companions = ClubProximityDao.companions(rows);
        addResults(actor, matches, companions);
        view.companions = new ArrayList<>(companions.values());

        Map<String, Long> firstDays = all.stream()
                .collect(Collectors.toMap(row -> row.actor, JointRow::day, Math::min));
        Map<String, List<JointRow>> days = rows.stream().collect(Collectors.groupingBy(
                row -> row.day() + ":" + row.clubId, LinkedHashMap::new, Collectors.toList()));
        view.days = (int) rows.stream().mapToLong(JointRow::day).distinct().count();
        view.count = days.size();
        view.totalMs = ClubProximityDao.covered(rows);
        List<ClubEvent> events = read(view, "events", () -> dao.events(actor,
                rows.stream().map(row -> row.clubId).distinct().collect(Collectors.toList()),
                Instant.ofEpochMilli(rows.get(0).startedAtMs).minus(Duration.ofDays(2)),
                Instant.ofEpochMilli(rows.get(rows.size() - 1).endedAtMs).plus(Duration.ofDays(1))));
        List<AnalysisRow> analysed = read(view, "analyses", () -> links.myAnalyses(actor));
        Map<Long, Analysis> visible = read(view, "analyses", () -> activities.myAnalyses(actor)).stream()
                .collect(Collectors.toMap(row -> row.id, row -> row));
        List<Session> sessions = days.values().stream()
                .sorted(Comparator.comparingLong((List<JointRow> day) -> -day.get(0).startedAtMs))
                .map(day -> session(day, firstDays, events, matches, analysed, visible)).collect(Collectors.toList());
        view.matches = (int) sessions.stream().flatMap(session -> session.matches.stream())
                .mapToLong(match -> match.id).distinct().count();
        view.sessions = new ArrayList<>(sessions.subList(0, Math.min(MAX_SESSIONS, sessions.size())));
        for (OwnVideo video : read(view, "videos", () -> dao.unlinkedVideos(loginId(actor)))) {
            long uploaded = video.uploadedAt.toEpochMilli();
            view.sessions.stream()
                    .filter(session -> session.startedAtMs <= uploaded
                            && uploaded - session.endedAtMs <= UPLOAD_WINDOW.toMillis() && linkable(session))
                    .findFirst().ifPresent(session -> session.videos.add(video.view));
        }
        return view;
    }

    /** A video can only be linked to a match that was played or an event the viewer attends. */
    private static boolean linkable(Session session) {
        return session.matches.stream().anyMatch(match -> match.finished)
                || session.events.stream().anyMatch(event -> event.attending);
    }

    private static Session session(List<JointRow> rows, Map<String, Long> firstDays, List<ClubEvent> events,
            List<PlayedMatch> matches, List<AnalysisRow> analysed, Map<Long, Analysis> visible) {
        Session session = new Session();
        session.clubId = rows.get(0).clubId;
        session.clubName = rows.get(0).clubName;
        session.startedAtMs = rows.get(0).startedAtMs;
        session.endedAtMs = rows.stream().mapToLong(row -> row.endedAtMs).max().orElseThrow();
        session.totalMs = ClubProximityDao.covered(rows);
        Map<String, Person> people = people(rows);
        people.forEach((actor, person) -> person.first = firstDays.get(actor) == rows.get(0).day());
        session.people.addAll(people.values());

        Set<Long> eventIds = new HashSet<>();
        for (ClubEvent event : events) {
            if (event.clubId != session.clubId || during(rows, event.start.toEpochMilli(), event.end.toEpochMilli()).isEmpty()) continue;
            Event found = new Event();
            found.id = event.id;
            found.title = event.title;
            found.attending = event.attending;
            session.events.add(found);
            eventIds.add(event.id);
        }
        Set<Long> matchIds = new HashSet<>();
        for (PlayedMatch match : matches) {
            // A match of another club's gathering, or one moved to another day, is not part of this exercise.
            if (match.clubId != null && match.clubId != session.clubId) continue;
            boolean sameEvent = match.eventId != null && eventIds.contains(match.eventId) && sameDay(rows, match.matchDate);
            Set<String> present = (sameEvent ? rows : during(rows, match.matchDate)).stream().map(row -> row.actor)
                    .collect(Collectors.toSet());
            List<String> nearby = match.others.stream().filter(present::contains).map(actor -> people.get(actor).name)
                    .collect(Collectors.toList());
            if (nearby.isEmpty()) continue;
            Match found = new Match();
            found.id = match.id;
            found.title = match.title;
            found.matchDate = match.matchDate;
            found.matchType = match.matchType;
            found.finished = finished(match);
            found.eventId = match.eventId;
            found.recruitmentId = match.recruitmentId;
            found.linked = match.eventId != null || match.recruitmentId != null;
            found.nearbyPlayers = nearby;
            session.matches.add(found);
            matchIds.add(match.id);
        }
        for (AnalysisRow row : analysed) {
            if ((matchIds.contains(row.matchId) || eventIds.contains(row.eventId)) && visible.containsKey(row.view.id)) {
                session.analyses.add(visible.get(row.view.id));
            }
        }
        return session;
    }

    /** People by actor, the longest time together first. */
    static Map<String, Person> people(List<JointRow> rows) {
        Map<String, List<JointRow>> grouped = rows.stream()
                .collect(Collectors.groupingBy(row -> row.actor, LinkedHashMap::new, Collectors.toList()));
        Map<String, Person> people = new LinkedHashMap<>();
        grouped.entrySet().stream()
                .sorted(Comparator.comparingLong(entry -> -ClubProximityDao.covered(entry.getValue())))
                .forEach(entry -> {
                    List<JointRow> own = entry.getValue();
                    Person person = new Person();
                    person.key = own.get(0).key;
                    person.name = own.get(0).name;
                    person.level = own.get(0).level;
                    person.totalMs = ClubProximityDao.covered(own);
                    person.startedAtMs = own.get(0).startedAtMs;
                    person.endedAtMs = own.stream().mapToLong(row -> row.endedAtMs).max().orElseThrow();
                    people.put(entry.getKey(), person);
                });
        return people;
    }

    /** The parts of the records inside a period. Time before and after it is left out. */
    static List<JointRow> during(List<JointRow> rows, long start, long end) {
        return rows.stream().filter(row -> row.startedAtMs < end && row.endedAtMs > start)
                .map(row -> row.within(start, end)).collect(Collectors.toList());
    }

    private static boolean sameDay(List<JointRow> rows, String matchDate) {
        return startsAt(matchDate).filter(start -> start.toLocalDate().toEpochDay() == rows.get(0).day()).isPresent();
    }

    /** "2026-01-02 19:00 ~ 21:00" in Korean time. Without an end the match is taken to last an hour. */
    private static List<JointRow> during(List<JointRow> rows, String matchDate) {
        LocalDateTime start = startsAt(matchDate).orElse(null);
        if (start == null) return List.of();
        LocalDateTime end = endsAt(start, matchDate);
        return during(rows, start.atZone(CLUB_ZONE).toInstant().toEpochMilli(), end.atZone(CLUB_ZONE).toInstant().toEpochMilli());
    }

    /** The match tab marks a past match completed only when someone lists it, so its time counts as well. */
    private static boolean finished(PlayedMatch match) {
        return "COMPLETED".equals(match.status) || startsAt(match.matchDate)
                .filter(start -> endsAt(start, match.matchDate).isBefore(LocalDateTime.now(CLUB_ZONE))).isPresent();
    }

    private static LocalDateTime endsAt(LocalDateTime start, String matchDate) {
        LocalDateTime end = start.plusHours(1);
        if (matchDate.length() >= 24) {
            try {
                LocalDateTime written = start.toLocalDate().atTime(LocalTime.parse(matchDate.substring(19, 24)));
                if (written.isAfter(start)) end = written;
            } catch (DateTimeParseException ignored) {
                // The one-hour estimate stays.
            }
        }
        return end;
    }

    /** Adds finished matches each companion played with the viewer. */
    public void addResults(String actor, Map<String, Companion> companions) {
        if (!companions.isEmpty()) addResults(actor, dao.matches(actor), companions);
    }

    private static void addResults(String actor, List<PlayedMatch> matches, Map<String, Companion> companions) {
        for (PlayedMatch match : matches) {
            if (!finished(match)) continue;
            int winner = "단식".equals(match.matchType) && match.others.size() == 1 ? winner(match) : 0;
            match.others.stream().map(companions::get).filter(Objects::nonNull).forEach(companion -> {
                companion.matches++;
                if (winner == 0) return;
                if (winner > 0 == actor.equals(match.host)) companion.wins++;
                else companion.losses++;
            });
        }
    }

    /** Positive when the host won: by sets, or by points when no set was written. Same rule as the score board. */
    private static int winner(PlayedMatch match) {
        if (match.setScores == null || match.setScores.isBlank()) return Integer.compare(match.hostScore, match.otherScore);
        int host = 0;
        for (String set : match.setScores.split(",")) {
            String[] points = set.trim().split(":");
            if (points.length != 2 || !points[0].matches("[0-9]{1,3}") || !points[1].matches("[0-9]{1,3}")) continue;
            host += Integer.compare(Integer.parseInt(points[0]), Integer.parseInt(points[1]));
        }
        return host;
    }

    /** One unreadable source must not hide the records themselves. */
    private static <T> List<T> read(JointActivity view, String name, Supplier<List<T>> source) {
        try {
            return source.get();
        } catch (DataAccessException error) {
            LOG.log(Level.WARNING, "Joint activity could not read " + name, error);
            if (!view.unavailable.contains(name)) view.unavailable.add(name);
            return List.of();
        }
    }
}
