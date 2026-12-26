package com.rally.group.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.rally.analysis.dao.AnalysisDao;
import com.rally.analysis.dto.AnalysisDto;
import com.rally.analysis.service.AnalysisService;
import com.rally.group.dao.ActivityLinkDao;
import com.rally.group.dao.ActivityLinkDao.AnalysisRow;
import com.rally.group.dao.ActivityLinkDao.MatchRow;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.ActivityLinks.*;
import com.rally.group.dto.ClubCommunity.CheckIn;
import com.rally.group.dto.ClubCommunity.Event;
import com.rally.group.dto.JointActivity;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.Type;
import com.rally.group.proximity.dao.ClubProximityDao;
import com.rally.match.dto.MatchDto;
import com.rally.match.service.MatchService;
import java.io.IOException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.function.Consumer;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import static com.rally.group.service.GroupInput.*;
import static com.rally.group.service.MatchLinkService.*;

/** Connects a confirmed activity with the match, analysis and venue review records that other tabs own. */
@Service
public class ActivityLinkService {
    private final ActivityLinkDao links;
    private final ClubCommunityService clubs;
    private final RecruitmentService posts;
    private final RecruitmentDao postRows;
    private final ClubProximityDao proximity;
    private final MatchService matches;
    private final AnalysisDao analyses;
    private final AnalysisService results;
    private final GroupAlertDao alerts;
    private final TransactionTemplate transactions;

    public ActivityLinkService(ActivityLinkDao links, ClubCommunityService clubs, RecruitmentService posts,
            RecruitmentDao postRows, ClubProximityDao proximity, MatchService matches, AnalysisDao analyses,
            AnalysisService results, GroupAlertDao alerts,
            @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.links = links;
        this.clubs = clubs;
        this.posts = posts;
        this.postRows = postRows;
        this.proximity = proximity;
        this.matches = matches;
        this.analyses = analyses;
        this.results = results;
        this.alerts = alerts;
        this.transactions = transactions;
    }

    /** One activity as the viewer may see it. */
    private static final class Activity {
        Target target;
        long id;
        Long clubId, recruitmentId;
        String title;
        Instant start, end;
        boolean cancelled;
        List<String> confirmed = List.of();
        Event event;

        long startMs() {
            return start.toEpochMilli();
        }

        /** Without a written end the activity is taken to last four hours. */
        long endMs() {
            return (end == null ? start.plus(4, ChronoUnit.HOURS) : end).toEpochMilli();
        }

        String kind() {
            return target == Target.EVENT ? "EVENT" : "RECRUITMENT";
        }
    }

    private Activity activity(Target target, long id, String actor) {
        Activity activity = new Activity();
        activity.target = target;
        activity.id = id;
        if (target == Target.EVENT) {
            activity.clubId = links.eventClub(id).orElseThrow(() -> missing("모임 일정을 찾을 수 없습니다."));
            Event event = clubs.event(activity.clubId, id, actor);
            if (!event.attending && !ClubCommunityService.isMember(clubs.status(activity.clubId, actor))) {
                throw forbidden("동호회 회원과 일정 참가자만 확인할 수 있습니다.");
            }
            activity.event = event;
            activity.title = event.title;
            activity.start = Instant.parse(event.startsAt);
            activity.end = event.endsAt == null ? null : Instant.parse(event.endsAt);
            activity.cancelled = event.cancelled;
        } else if (target == Target.RECRUITMENT) {
            RecruitmentDto post = posts.requirePost(id);
            // A guest recruitment and its event are the same gathering, so only the event keeps links.
            if (post.eventId != null) return activity(Target.EVENT, post.eventId, actor);
            if (post.type == Type.MEMBER) throw conflict("회원 모집에는 경기를 연결할 수 없습니다.");
            activity.clubId = post.clubId;
            activity.recruitmentId = id;
            activity.title = post.title;
            activity.start = Instant.parse(post.startsAt);
            activity.cancelled = post.isCancelled();
        } else {
            MatchRow link = links.match(id).orElse(null);
            MatchDto match = match(id, actor);
            if (link != null) {
                activity.clubId = link.clubId;
                activity.recruitmentId = link.recruitmentId;
            }
            activity.title = match.getTitle();
        }
        activity.confirmed = links.confirmed(target, id);
        if (target != Target.EVENT && !activity.confirmed.contains(actor)) {
            throw forbidden("함께 참가한 회원만 확인할 수 있습니다.");
        }
        return activity;
    }

    private MatchDto match(long id, String actor) {
        return matches.getMatches(loginId(actor)).stream().filter(match -> match.getId() == id).findFirst()
                .orElseThrow(() -> missing("경기를 찾을 수 없습니다."));
    }

    public View view(Target target, long id, String actor) {
        Activity activity = activity(target, id, actor);
        View view = new View();
        view.target = activity.target;
        view.id = activity.id;
        view.participant = activity.confirmed.contains(actor);
        view.canAddMatch = canAddMatch(activity, actor);
        if (view.participant) {
            Map<String, Person> people = links.people(activity.target, activity.id, activity.confirmed, actor);
            if (activity.start != null) {
                Set<String> peers = nearby(activity, actor);
                people.forEach((person, row) -> row.nearby = peers.contains(person));
            }
            view.people = new ArrayList<>(people.values());
            view.linkedVideos = links.myAnalyses(actor).stream().filter(row -> actor.equals(row.actor))
                    .map(row -> row.videoId).collect(Collectors.toList());
        }
        if (activity.target != Target.MATCH) view.matches = linkedMatches(activity, actor);
        view.analyses = links.analyses(activity.target, activity.id).stream()
                .filter(row -> visible(row, actor, view.participant))
                .map(row -> analysis(row, actor, view.participant)).collect(Collectors.toList());
        if (activity.target == Target.EVENT) view.review = review(activity, actor);
        return view;
    }

    private Set<String> nearby(Activity activity, String actor) {
        return proximity.peers(actor, activity.target == Target.EVENT ? activity.clubId : null,
                activity.startMs(), activity.endMs());
    }

    private boolean canAddMatch(Activity activity, String actor) {
        return activity.target != Target.MATCH && !activity.cancelled
                && activity.confirmed.size() > 1 && activity.confirmed.contains(actor);
    }

    private List<LinkedMatch> linkedMatches(Activity activity, String actor) {
        List<MatchRow> rows = links.matches(activity.target, activity.id);
        if (rows.isEmpty()) return List.of();
        String viewer = loginId(actor);
        Map<Long, MatchDto> all = matches.getMatches(viewer).stream()
                .collect(Collectors.toMap(MatchDto::getId, Function.identity()));
        List<LinkedMatch> result = new ArrayList<>();
        for (MatchRow row : rows) {
            MatchDto match = all.get(row.matchId);
            if (match == null) continue; // Deleted between the two reads.
            boolean host = actor.equals(row.host);
            if (!host) match.setHostId("");
            List<String> players = links.confirmed(Target.MATCH, row.matchId);
            result.add(new LinkedMatch(match, links.people(Target.MATCH, row.matchId, players, actor).values().stream()
                    .map(person -> person.name).collect(Collectors.toList()),
                    host, players.contains(actor), row.createdHere, !onActivityDay(activity, row.matchDate)));
        }
        return result;
    }

    private static boolean onActivityDay(Activity activity, String matchDate) {
        LocalDate first = activity.start.atZone(CLUB_ZONE).toLocalDate();
        LocalDate last = activity.end == null ? first : activity.end.atZone(CLUB_ZONE).toLocalDate();
        return startsAt(matchDate).map(start -> !start.toLocalDate().isBefore(first) && !start.toLocalDate().isAfter(last))
                .orElse(false);
    }

    public View addMatch(Target target, long id, String actor, NewMatch input) {
        input.title = text(input.title, "경기 제목", 120, true);
        input.locationName = text(input.locationName, "장소", 100, true);
        input.locationAddress = text(input.locationAddress, "주소", 200, false);
        input.venueType = text(input.venueType, "시설 유형", 20, false);
        if (input.venueType.isEmpty()) input.venueType = "체육관";
        int others = "단식".equals(input.matchType) ? 1 : "복식".equals(input.matchType) ? 3 : 0;
        if (others == 0) throw invalid("단식 또는 복식을 선택해 주세요.");
        String endTime = endTime(input.matchDate);
        return change(target, id, actor, activity -> {
            if (!canAddMatch(activity, actor)) throw conflict("참가가 확정된 회원이 두 명 이상일 때 참가자가 경기를 등록할 수 있습니다.");
            if (!onActivityDay(activity, input.matchDate)) throw invalid("경기는 모임이 열리는 날짜로 등록해 주세요.");
            Set<String> chosen = input.players == null ? Set.of() : Set.copyOf(new java.util.HashSet<>(input.players));
            List<String> players = new ArrayList<>();
            links.people(activity.target, activity.id, activity.confirmed, actor).forEach((person, row) -> {
                if (!row.me && chosen.contains(row.key)) players.add(person);
            });
            if (players.size() != chosen.size()) throw conflict("참가자가 바뀌었습니다. 다시 선택해 주세요.");
            if (players.isEmpty() || players.size() > others) {
                throw invalid("함께 경기할 참가자를 " + (others == 1 ? "1명" : "1명부터 3명까지") + " 선택해 주세요.");
            }
            long matchId = links.createMatch(input, endTime, loginId(actor));
            links.addPlayer(matchId, loginId(actor));
            for (String player : players) links.addPlayer(matchId, loginId(player));
            links.link(matchId, activity.target, activity.id, actor, true);
            alerts.notifyOthers(players, actor, activity.kind(), "경기 참가자로 등록되었습니다 · " + input.title,
                    activity.clubId, activity.recruitmentId);
        });
    }

    private static String endTime(String matchDate) {
        if (matchDate == null || !matchDate.matches("\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2} ~ \\d{2}:\\d{2}")) {
            throw invalid("경기 일시를 확인해 주세요.");
        }
        try {
            LocalTime end = LocalTime.parse(matchDate.substring(19));
            LocalTime start = startsAt(matchDate).orElseThrow(() -> invalid("경기 일시를 확인해 주세요.")).toLocalTime();
            if (!end.isAfter(start)) throw invalid("종료 시간은 시작 시간 이후여야 합니다.");
            return matchDate.substring(19);
        } catch (DateTimeParseException error) {
            throw invalid("경기 일시를 확인해 주세요.");
        }
    }

    /** The viewer's own unlinked matches on the day of the activity, played only by its participants. */
    public List<MatchDto> linkable(Target target, long id, String actor) {
        Activity activity = activity(target, id, actor);
        if (!canAddMatch(activity, actor)) return List.of();
        Set<Long> linked = links.hiddenMatches(null);
        return matches.getMatches(loginId(actor)).stream()
                .filter(match -> actor.equals("user:" + match.getHostId()) && !linked.contains(match.getId())
                        && onActivityDay(activity, match.getMatchDate()) && playedByParticipants(activity, match.getId()))
                .collect(Collectors.toList());
    }

    /** An outsider's name and result must not reach the club, and nobody can join once the match is linked. */
    private boolean playedByParticipants(Activity activity, long matchId) {
        List<String> players = links.confirmed(Target.MATCH, matchId);
        return players.size() > 1 && activity.confirmed.containsAll(players);
    }

    public View linkMatch(Target target, long id, String actor, Long matchId) {
        if (matchId == null) throw invalid("연결할 경기를 선택해 주세요.");
        if (linkable(target, id, actor).stream().noneMatch(match -> match.getId().equals(matchId))) {
            throw conflict("모임 날짜에 내가 등록하고 모임의 확정 참가자끼리 하는 경기만 한 번 연결할 수 있습니다.");
        }
        return change(target, id, actor, activity -> {
            if (!canAddMatch(activity, actor)) throw conflict("현재 경기를 연결할 수 없는 모임입니다.");
            links.lockMatch(matchId);
            if (!playedByParticipants(activity, matchId)) throw conflict("경기나 모임의 참가자가 바뀌었습니다. 다시 확인해 주세요.");
            try {
                links.link(matchId, activity.target, activity.id, actor, false);
            } catch (DuplicateKeyException error) {
                throw conflict("이미 다른 모임에 연결된 경기입니다.");
            }
        });
    }

    /** Only a match that was public before may return to the public list. */
    public void unlinkMatch(long matchId, String actor) {
        MatchRow link = links.match(matchId).orElseThrow(() -> missing("연결된 경기를 찾을 수 없습니다."));
        if (!actor.equals(link.host)) throw forbidden("경기 등록자만 연결을 해제할 수 있습니다.");
        if (link.createdHere) throw conflict("모임에서 등록한 경기는 연결을 해제하는 대신 삭제해 주세요.");
        links.unlink(matchId);
    }

    /** People are added by someone else, so they can take themselves out until there is a record of the match. */
    public void leaveMatch(long matchId, String actor) {
        MatchRow link = links.match(matchId).orElseThrow(() -> missing("연결된 경기를 찾을 수 없습니다."));
        if (actor.equals(link.host)) throw conflict("등록자는 경기를 삭제할 수 있습니다.");
        if (!links.confirmed(Target.MATCH, matchId).contains(actor)) throw missing("참가한 경기가 아닙니다.");
        if (matches.hasRecords(matchId) || !links.removePlayer(matchId, loginId(actor))) {
            throw conflict("점수나 기록이 남은 경기에서는 빠질 수 없습니다.");
        }
    }

    public List<MatchLink> myMatches(String actor) {
        return links.myMatches(actor);
    }

    public View addAnalysis(Target target, long id, String actor, NewAnalysis input) {
        AnalysisDto video = analyses.findMyVideo(uuid(input.videoId).toString(), loginId(actor));
        if (video == null) throw missing("내 영상 분석을 찾을 수 없습니다.");
        return change(target, id, actor, activity -> {
            if (!activity.confirmed.contains(actor)) throw forbidden("참가자만 영상 분석을 연결할 수 있습니다.");
            String subject = input.subject == null ? actor
                    : links.people(activity.target, activity.id, activity.confirmed, actor).entrySet().stream()
                    .filter(person -> person.getValue().key.equals(input.subject)).map(Map.Entry::getKey).findFirst()
                    .orElseThrow(() -> conflict("참가자가 바뀌었습니다. 분석 대상을 다시 선택해 주세요."));
            try {
                links.linkAnalysis(video.getId(), activity.target, activity.id, actor, subject);
            } catch (DuplicateKeyException error) {
                throw conflict("이미 다른 활동에 연결된 영상입니다.");
            }
        });
    }

    public void shareAnalysis(long linkId, String actor, Boolean shared) {
        if (shared == null) throw invalid("공유 여부를 선택해 주세요.");
        AnalysisRow link = requireAnalysis(linkId);
        if (!actor.equals(link.actor)) throw forbidden("영상을 올린 회원만 공유를 변경할 수 있습니다.");
        if (link.view.shared == shared) return;
        links.shareAnalysis(linkId, shared);
        if (shared && !actor.equals(link.subject) && !link.view.subjectAgreed) {
            MatchRow match = link.matchId == null ? null : links.match(link.matchId).orElse(null);
            Long clubId = match != null ? match.clubId : link.eventId == null ? null : links.eventClub(link.eventId).orElse(null);
            Long recruitmentId = match != null ? match.recruitmentId : link.recruitmentId;
            alerts.send(link.subject, recruitmentId != null ? "RECRUITMENT" : "EVENT",
                    "내 영상 분석 공유 동의 요청 · " + link.view.activity, clubId, recruitmentId);
        }
    }

    public void agreeAnalysis(long linkId, String actor, Boolean agreed) {
        if (agreed == null) throw invalid("동의 여부를 선택해 주세요.");
        AnalysisRow link = requireAnalysis(linkId);
        if (!actor.equals(link.subject) || actor.equals(link.actor)) throw forbidden("분석된 선수만 동의할 수 있습니다.");
        links.agreeAnalysis(linkId, agreed);
    }

    public void removeAnalysis(long linkId, String actor) {
        if (!actor.equals(requireAnalysis(linkId).actor)) throw forbidden("영상을 올린 회원만 연결을 해제할 수 있습니다.");
        links.unlinkAnalysis(linkId);
    }

    public JsonNode result(long linkId, String actor) {
        AnalysisRow link = requireAnalysis(linkId);
        Target target = link.matchId != null ? Target.MATCH : link.eventId != null ? Target.EVENT : Target.RECRUITMENT;
        long id = link.matchId != null ? link.matchId : link.eventId != null ? link.eventId : link.recruitmentId;
        boolean participant = links.confirmed(target, id).contains(actor);
        // The same answer for hidden and missing links does not reveal that a private analysis exists.
        if (!canOpen(link, actor, participant)) throw missing("공유된 분석 결과를 찾을 수 없습니다.");
        try {
            JsonNode result = results.result(uuid(link.videoId));
            if (result == null) throw missing("저장된 분석 결과를 찾을 수 없습니다.");
            return result;
        } catch (IOException error) {
            throw new IllegalStateException("Unable to read the analysis result", error);
        }
    }

    public List<Analysis> myAnalyses(String actor) {
        return links.myAnalyses(actor).stream().filter(row -> visible(row, actor, false))
                .map(row -> analysis(row, actor, false)).collect(Collectors.toList());
    }

    private AnalysisRow requireAnalysis(long linkId) {
        return links.analysis(linkId).orElseThrow(() -> missing("연결된 영상 분석을 찾을 수 없습니다."));
    }

    private static boolean visible(AnalysisRow link, String actor, boolean participant) {
        return actor.equals(link.subject) || canOpen(link, actor, participant);
    }

    private static boolean canOpen(AnalysisRow link, String actor, boolean participant) {
        if (actor.equals(link.actor)) return true;
        if (!link.view.shared) return false;
        return actor.equals(link.subject) || (participant && (link.view.subjectAgreed || link.actor.equals(link.subject)));
    }

    private static Analysis analysis(AnalysisRow link, String actor, boolean participant) {
        Analysis view = link.view;
        view.mine = actor.equals(link.actor);
        view.aboutMe = actor.equals(link.subject);
        view.canOpen = canOpen(link, actor, participant) && "COMPLETED".equals(view.status);
        if (view.mine) view.videoId = link.videoId;
        return view;
    }

    private static UUID uuid(String value) {
        try {
            return UUID.fromString(value == null ? "" : value);
        } catch (IllegalArgumentException error) {
            throw invalid("영상 분석 번호를 확인해 주세요.");
        }
    }

    private ReviewState review(Activity activity, String actor) {
        ReviewState state = new ReviewState();
        state.mine = links.myReview(activity.id, actor).orElse(null);
        Event event = activity.event;
        Instant end = activity.end == null ? activity.start : activity.end;
        if (state.mine != null) return state;
        if (!activity.confirmed.contains(actor)) state.reason = "일정에 참가한 회원만 작성할 수 있습니다.";
        else if (end.isAfter(Instant.now())) state.reason = "일정이 끝난 뒤 작성할 수 있습니다.";
        else if (event.venueInfo == null) state.reason = "지도에서 선택한 장소가 아니어서 구장을 확인할 수 없습니다.";
        else if (links.reviewedByMatch(activity.id, actor)) state.reason = "연결된 경기에서 이미 구장 리뷰를 작성했습니다.";
        else if (!links.present(activity.id, actor)) state.reason = "운영진이 출석을 확인하면 작성할 수 있습니다.";
        else state.canWrite = true;
        return state;
    }

    public View addReview(long eventId, String actor, NewReview input) {
        int rating = number(input.rating, 1, 5, "평점");
        String content = text(input.content, "리뷰", 1000, true);
        return change(Target.EVENT, eventId, actor, activity -> {
            ReviewState state = review(activity, actor);
            if (!state.canWrite) throw conflict(state.reason == null ? "이미 리뷰를 작성했습니다." : state.reason);
            links.addReview(activity.id, actor, rating, content);
        });
    }

    public void deleteReview(long id, String actor) {
        if (!links.deleteReview(id, actor)) throw missing("내가 작성한 리뷰를 찾을 수 없습니다.");
    }

    /** Check-in keys of participants the manager's own phone met. It helps the manager look, and never marks anyone. */
    public List<String> nearbyParticipants(long eventId, String actor) {
        Activity activity = activity(Target.EVENT, eventId, actor);
        clubs.requireManager(activity.clubId, actor);
        Set<String> peers = nearby(activity, actor);
        return clubs.checkIns(activity.clubId, eventId, actor).stream().map((CheckIn row) -> row.key)
                .filter(key -> peers.stream().anyMatch(peer -> key.equals(sha256(eventId + ":" + peer))))
                .collect(Collectors.toList());
    }

    /** Who the viewer's phone recorded during the event, with only the time inside it. Attendance is still marked by hand. */
    public List<JointActivity.Person> eventRecords(long eventId, String actor) {
        Activity activity = activity(Target.EVENT, eventId, actor);
        Set<String> expected = new HashSet<>(clubs.memberActors(activity.clubId));
        expected.addAll(activity.confirmed);
        List<ClubProximityDao.JointRow> rows = proximity.joint(actor).stream()
                .filter(row -> row.clubId == null ? expected.contains(row.actor) : row.clubId.equals(activity.clubId))
                .collect(Collectors.toList());
        Map<String, JointActivity.Person> people = JointActivityService.people(
                JointActivityService.during(rows, activity.startMs(), activity.endMs()));
        people.forEach((person, row) -> row.participant = activity.confirmed.contains(person));
        return new ArrayList<>(people.values());
    }

    private static String sha256(String value) {
        try {
            byte[] hash = java.security.MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(java.nio.charset.StandardCharsets.UTF_8));
            return String.format("%064x", new java.math.BigInteger(1, hash));
        } catch (java.security.NoSuchAlgorithmException error) {
            throw new IllegalStateException(error);
        }
    }

    /** Locks the club, then the recruitment, so participants cannot change while a link is saved. */
    private View change(Target target, long id, String actor, Consumer<Activity> action) {
        Activity found = activity(target, id, actor);
        transactions.executeWithoutResult(transaction -> {
            if (found.clubId != null && found.target != Target.MATCH) {
                clubs.lockClub(found.clubId);
                clubs.requireOpen(found.clubId);
            }
            if (found.target == Target.RECRUITMENT) postRows.lock(found.id);
            action.accept(activity(found.target, found.id, actor));
        });
        return view(found.target, found.id, actor);
    }
}
