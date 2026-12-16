package com.rally.group.service;

import com.rally.group.dao.ClubDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.GroupCompetitionDao;
import com.rally.group.dto.GroupCompetition.*;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Consumer;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import static com.rally.group.service.GroupInput.*;

@Service
public class CompetitionService {
    private final ClubDao clubs;
    private final ClubCommunityService community;
    private final GroupCompetitionDao competitions;
    private final GroupAlertDao alerts;
    private final TransactionTemplate transactions;

    public CompetitionService(ClubDao clubs, ClubCommunityService community, GroupCompetitionDao competitions,
            GroupAlertDao alerts, @Qualifier("groupTransactions") TransactionTemplate transactions) {
        this.clubs = clubs;
        this.community = community;
        this.competitions = competitions;
        this.alerts = alerts;
        this.transactions = transactions;
    }

    public List<Header> list(String actor) {
        return competitions.list(actor);
    }

    public Detail detail(long id, String actor) {
        return transactions.execute(transaction -> view(visible(id, actor), actor));
    }

    public Detail create(String actor, Input input) {
        if (input.hostClubId == null || input.kind == null) throw invalid("주최 동호회와 대회 유형을 선택해 주세요.");
        input.title = text(input.title, "대회명", 120, true);
        input.venue = text(input.venue, "장소", 120, true);
        LocalDateTime startsAt = LocalDateTime.ofInstant(future(input.startsAt, "대회 시작 일시"), ZoneOffset.UTC);
        return transactions.execute(transaction -> {
            long clubId = input.hostClubId;
            community.lockClub(clubId);
            community.requireOwner(clubId, actor);
            var existing = competitions.existing(clubId, input.title, startsAt);
            if (existing.isPresent()) {
                Header competition = existing.get();
                if (competition.kind != input.kind || !competition.venue.equals(input.venue)) {
                    throw conflict("같은 이름과 시작 일시의 대회가 있습니다.");
                }
                return view(competition, actor);
            }
            long id = competitions.create(input, startsAt);
            competitions.addTeam(id, clubId, Invitation.ACCEPTED);
            return view(visible(id, actor), actor);
        });
    }

    public Detail invite(long id, long clubId, String actor) {
        return change(id, actor, header -> {
            community.requireOwner(header.hostClubId, actor);
            requireForming(header);
            List<Team> teams = competitions.teams(id, actor);
            if (teams.stream().anyMatch(team -> team.clubId == clubId && team.status != Invitation.DECLINED)) return;
            long occupied = teams.stream().filter(team -> team.status != Invitation.DECLINED).count();
            if (occupied >= header.kind.maximumClubs) throw conflict("초대할 수 있는 동호회 수를 초과했습니다.");
            String invitedOwner = clubs.owner(clubId).orElseThrow(() -> missing("초대할 동호회를 찾을 수 없습니다."));
            if (teams.stream().anyMatch(team -> team.clubId == clubId)) {
                competitions.decide(id, clubId, Invitation.INVITED);
            } else {
                competitions.addTeam(id, clubId, Invitation.INVITED);
            }
            alerts.send(invitedOwner, "COMPETITION", "동호회 대회 초대 · " + header.title, clubId, null);
        });
    }

    public Detail respond(long id, long clubId, String actor, Invitation decision) {
        if (decision != Invitation.ACCEPTED && decision != Invitation.DECLINED) throw invalid("초대 수락 또는 거절을 선택해 주세요.");
        return change(id, actor, header -> {
            community.requireOwner(clubId, actor);
            requireForming(header);
            Team team = competitions.teams(id, actor).stream().filter(item -> item.clubId == clubId)
                    .findFirst().orElseThrow(() -> missing("동호회 초대를 찾을 수 없습니다."));
            if (team.status == decision) return;
            if (team.status != Invitation.INVITED) throw conflict("응답할 수 있는 초대가 없습니다.");
            competitions.decide(id, clubId, decision);
            clubs.owner(header.hostClubId).filter(owner -> !owner.equals(actor)).ifPresent(owner ->
                    alerts.send(owner, "COMPETITION", (decision == Invitation.ACCEPTED ? "초대 수락 · " : "초대 거절 · ")
                            + header.title, header.hostClubId, null));
        });
    }

    public Detail withdraw(long id, long clubId, String actor) {
        return change(id, actor, header -> {
            community.requireOwner(header.hostClubId, actor);
            requireForming(header);
            var team = competitions.teams(id, actor).stream().filter(item -> item.clubId == clubId).findFirst();
            if (team.isEmpty()) return;
            if (team.get().status == Invitation.ACCEPTED) throw conflict("참가를 확정한 동호회의 초대는 회수할 수 없습니다.");
            competitions.withdraw(id, clubId);
        });
    }

    public Detail buildFixtures(long id, String actor) {
        return change(id, actor, header -> {
            community.requireOwner(header.hostClubId, actor);
            if (header.state == State.READY || header.state == State.COMPLETED) return;
            requireForming(header);
            List<Team> teams = competitions.teams(id, actor);
            if (teams.stream().anyMatch(team -> team.status == Invitation.INVITED)) {
                throw conflict("대진을 만들기 전에 응답 대기 중인 초대를 처리해 주세요.");
            }
            List<Long> accepted = teams.stream().filter(team -> team.status == Invitation.ACCEPTED)
                    .map(team -> team.clubId).collect(Collectors.toList());
            if (accepted.size() < header.kind.minimumClubs) throw conflict("참가 동호회가 부족합니다.");
            competitions.addFixtures(id, roundRobin(accepted));
            competitions.setState(id, State.READY);
            notifyOwners(accepted, actor, "대진 확정 · " + header.title);
        });
    }

    public Detail score(long id, long fixture, String actor, Integer first, Integer second) {
        int firstScore = number(first, 0, 999, "첫 번째 팀 점수");
        int secondScore = number(second, 0, 999, "두 번째 팀 점수");
        if (firstScore == secondScore) throw invalid("승패가 결정된 점수를 입력해 주세요.");
        return change(id, actor, header -> {
            community.requireOwner(header.hostClubId, actor);
            if ((header.state != State.READY && header.state != State.COMPLETED)
                    || Instant.parse(header.startsAt).isAfter(Instant.now())) {
                throw conflict("대회 시작 후 확정된 대진에 결과를 기록할 수 있습니다.");
            }
            Fixture current = competitions.fixtures(id).stream().filter(row -> row.id == fixture).findFirst()
                    .orElseThrow(() -> missing("대진을 찾을 수 없습니다."));
            if (Integer.valueOf(firstScore).equals(current.firstScore) && Integer.valueOf(secondScore).equals(current.secondScore)) return;
            competitions.score(id, fixture, firstScore, secondScore);
            if (header.state == State.READY && competitions.fixtures(id).stream().allMatch(row -> row.firstScore != null)) {
                competitions.setState(id, State.COMPLETED);
                notifyOwners(competitions.teams(id, actor).stream().filter(team -> team.status == Invitation.ACCEPTED)
                        .map(team -> team.clubId).collect(Collectors.toList()), actor, "대회 종료 · " + header.title);
            }
        });
    }

    public Detail cancel(long id, String actor) {
        return change(id, actor, header -> {
            community.requireOwner(header.hostClubId, actor);
            if (header.state == State.CANCELLED) return;
            if (competitions.fixtures(id).stream().anyMatch(row -> row.firstScore != null)) {
                throw conflict("결과가 기록된 대회는 취소할 수 없습니다.");
            }
            competitions.setState(id, State.CANCELLED);
            notifyOwners(competitions.teams(id, actor).stream().filter(team -> team.status != Invitation.DECLINED)
                    .map(team -> team.clubId).collect(Collectors.toList()), actor, "대회 취소 · " + header.title);
        });
    }

    private Detail change(long id, String actor, Consumer<Header> action) {
        return transactions.execute(transaction -> {
            if (!competitions.lock(id)) throw missing("대회를 찾을 수 없습니다.");
            action.accept(visible(id, actor));
            return view(visible(id, actor), actor);
        });
    }

    private Header visible(long id, String actor) {
        return competitions.visible(id, actor).orElseThrow(() -> missing("볼 수 있는 대회를 찾을 수 없습니다."));
    }

    private Detail view(Header header, String actor) {
        List<Team> teams = competitions.teams(header.id, actor);
        List<Fixture> fixtures = competitions.fixtures(header.id);
        boolean manager = teams.stream().anyMatch(team -> team.clubId == header.hostClubId && team.managed);
        List<Standing> standings = header.kind == Kind.LEAGUE ? standings(teams, fixtures) : List.of();
        return new Detail(header, manager, teams, fixtures, standings);
    }

    private void notifyOwners(List<Long> ids, String sender, String title) {
        Set<String> notified = new HashSet<>();
        for (long clubId : ids) {
            clubs.owner(clubId).filter(owner -> !owner.equals(sender) && notified.add(owner))
                    .ifPresent(owner -> alerts.send(owner, "COMPETITION", title, clubId, null));
        }
    }

    private static void requireForming(Header header) {
        if (header.state != State.FORMING) throw conflict("참가 동호회를 모집 중인 대회에서만 이 작업을 할 수 있습니다.");
    }

    private static List<Fixture> roundRobin(List<Long> accepted) {
        List<Long> rotation = new ArrayList<>(accepted);
        if (rotation.size() % 2 != 0) rotation.add(null);
        List<Fixture> fixtures = new ArrayList<>();
        for (int round = 1; round < rotation.size(); round++) {
            for (int index = 0; index < rotation.size() / 2; index++) {
                Long first = rotation.get(index);
                Long second = rotation.get(rotation.size() - 1 - index);
                if (first != null && second != null) fixtures.add(new Fixture(0, first, second, round, null, null));
            }
            rotation.add(1, rotation.remove(rotation.size() - 1));
        }
        return fixtures;
    }

    private static List<Standing> standings(List<Team> teams, List<Fixture> fixtures) {
        Map<Long, Standing> totals = new LinkedHashMap<>();
        teams.stream().filter(team -> team.status == Invitation.ACCEPTED)
                .forEach(team -> totals.put(team.clubId, new Standing(team.clubId, team.name)));
        for (Fixture row : fixtures) {
            if (row.firstScore == null) continue;
            totals.get(row.firstClubId).record(row.firstScore, row.secondScore);
            totals.get(row.secondClubId).record(row.secondScore, row.firstScore);
        }
        return totals.values().stream().sorted(Comparator.<Standing>comparingInt(row -> row.wins).reversed()
                .thenComparing(Comparator.comparingInt(Standing::getDifference).reversed())
                .thenComparing(row -> row.name).thenComparingLong(row -> row.clubId)).collect(Collectors.toList());
    }
}
