package com.rally.group.service;

import com.rally.group.dao.ActivityLinkDao;
import com.rally.group.dao.ActivityLinkDao.MatchRow;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dto.ActivityLinks.Target;
import java.sql.SQLException;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import org.springframework.jdbc.BadSqlGrammarException;
import org.springframework.stereotype.Service;

/** Keeps matches that belong to a club event or recruitment private and in step with its participants. */
@Service
public class MatchLinkService {
    static final ZoneId CLUB_ZONE = ZoneId.of("Asia/Seoul");
    private static final DateTimeFormatter MATCH_TIME = DateTimeFormatter.ofPattern("uuuu-MM-dd HH:mm");
    private static final int MISSING_TABLE = 1146;
    private final ActivityLinkDao links;
    private final GroupAlertDao alerts;

    public MatchLinkService(ActivityLinkDao links, GroupAlertDao alerts) {
        this.links = links;
        this.alerts = alerts;
    }

    /** Matches to leave out of the public list for this login, or for a signed-out visitor when null. */
    public Set<Long> hiddenFrom(String loginId) {
        try {
            return links.hiddenMatches(loginId);
        } catch (BadSqlGrammarException error) {
            if (notInstalled(error)) return Set.of();
            throw error;
        }
    }

    public boolean isLinked(long matchId) {
        try {
            return links.match(matchId).isPresent();
        } catch (BadSqlGrammarException error) {
            if (notInstalled(error)) return false;
            throw error;
        }
    }

    /** Without the link tables no match can be linked yet, so the match tab keeps working before migration 008. */
    private static boolean notInstalled(BadSqlGrammarException error) {
        SQLException cause = error.getSQLException();
        return cause != null && cause.getErrorCode() == MISSING_TABLE;
    }

    /** Call inside the club transaction after events, participants or club recruitments change. */
    void syncClub(long clubId) {
        sync(links.unplayed(clubId, null));
    }

    void syncRecruitment(long recruitmentId, Long clubId) {
        sync(links.unplayed(clubId, recruitmentId));
    }

    private void sync(List<MatchRow> matches) {
        LocalDateTime now = LocalDateTime.now(CLUB_ZONE);
        for (MatchRow match : matches) {
            if (startsAt(match.matchDate).filter(now::isBefore).isEmpty()) continue;
            Target target = match.eventId != null ? Target.EVENT : Target.RECRUITMENT;
            List<String> confirmed = links.confirmed(target, match.eventId != null ? match.eventId : match.recruitmentId);
            if (!confirmed.contains(match.host)) {
                if (!match.createdHere) {
                    links.unlink(match.matchId);
                    continue;
                }
                List<String> players = links.confirmed(Target.MATCH, match.matchId);
                links.deleteMatch(match.matchId);
                // A cancelled activity has already told everyone.
                if (!confirmed.isEmpty()) alerts.notifyOthers(players, match.host, kind(match),
                        "등록자의 참가 취소로 경기 취소 · " + match.title, match.clubId, match.recruitmentId);
            } else if (match.createdHere) {
                for (String player : links.confirmed(Target.MATCH, match.matchId)) {
                    if (!confirmed.contains(player)) links.removePlayer(match.matchId, loginId(player));
                }
            }
        }
    }

    static String kind(MatchRow match) {
        return match.eventId != null ? "EVENT" : "RECRUITMENT";
    }

    static String loginId(String actor) {
        return actor.substring(actor.indexOf(':') + 1);
    }

    /** Match dates are stored as "yyyy-MM-dd HH:mm ~ HH:mm" in Korean time. */
    static Optional<LocalDateTime> startsAt(String matchDate) {
        if (matchDate == null || matchDate.length() < 16) return Optional.empty();
        try {
            return Optional.of(LocalDateTime.parse(matchDate.substring(0, 16), MATCH_TIME));
        } catch (DateTimeParseException error) {
            return Optional.empty();
        }
    }
}
