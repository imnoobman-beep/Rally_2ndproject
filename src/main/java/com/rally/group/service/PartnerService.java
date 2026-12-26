package com.rally.group.service;

import com.rally.group.dao.ActivityLinkDao;
import com.rally.group.dao.GroupAlertDao;
import com.rally.group.dao.PartnerPreferenceDao;
import com.rally.group.dao.RecruitmentDao;
import com.rally.group.dto.ActivityHistory.Companion;
import com.rally.group.dto.ActivityLinks.Person;
import com.rally.group.dto.ActivityLinks.Target;
import com.rally.group.dto.PartnerHome;
import com.rally.group.dto.PartnerHome.Match;
import com.rally.group.dto.PartnerHome.Preference;
import com.rally.group.dto.PartnerHome.Suggestion;
import com.rally.group.dto.RecruitmentDto;
import com.rally.group.dto.RecruitmentDto.State;
import com.rally.group.dto.RecruitmentDto.Type;
import com.rally.group.proximity.dao.ClubProximityDao;
import java.time.Instant;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import static com.rally.group.service.GroupInput.*;

@Service
public class PartnerService {
    private static final ZoneId CLUB_ZONE = ZoneId.of("Asia/Seoul");
    private final PartnerPreferenceDao preferences;
    private final RecruitmentDao posts;
    private final RecruitmentService recruitments;
    private final ClubProximityDao proximity;
    private final GroupAlertDao alerts;
    private final ActivityLinkDao links;
    private final JointActivityService joint;

    public PartnerService(PartnerPreferenceDao preferences, RecruitmentDao posts, RecruitmentService recruitments,
            ClubProximityDao proximity, GroupAlertDao alerts, ActivityLinkDao links, JointActivityService joint) {
        this.preferences = preferences;
        this.posts = posts;
        this.recruitments = recruitments;
        this.proximity = proximity;
        this.alerts = alerts;
        this.links = links;
        this.joint = joint;
    }

    public PartnerHome view(String actor) {
        Preference preference = preferences.load(actor);
        Map<String, Companion> companions = proximity.companions(actor);
        List<Suggestion> suggestions = posts.availablePartners(actor).stream()
                .filter(post -> post.state == State.OPEN)
                .map(post -> new Suggestion(post, reasons(preference, post, companions.get(post.authorActor))))
                .sorted(Comparator.<Suggestion>comparingInt(suggestion -> suggestion.reasons.size()).reversed()
                        .thenComparing(suggestion -> Instant.parse(suggestion.post.startsAt))
                        .thenComparingLong(suggestion -> suggestion.post.id))
                .limit(30).collect(Collectors.toList());
        List<Match> matches = posts.partnerMatches(actor);
        for (Suggestion suggestion : suggestions) {
            Companion companion = companions.get(suggestion.post.authorActor);
            if (companion != null && companion.recruitmentId == null) companion.recruitmentId = suggestion.post.id;
        }
        List<Companion> recommended = new ArrayList<>(companions.values());
        // Earlier partners without a Bluetooth record still have a level and matches.
        Map<String, Companion> known = new HashMap<>(companions);
        List<String> others = matches.stream().map(match -> match.partnerActor).filter(partner -> !known.containsKey(partner))
                .distinct().collect(Collectors.toList());
        links.people(Target.RECRUITMENT, 0, others, actor).forEach((partner, person) -> known.put(partner, record(person)));
        joint.addResults(actor, known);
        for (Match match : matches) {
            match.record = known.get(match.partnerActor);
            if (match.record != null) match.daysTogether = match.record.days;
        }
        return new PartnerHome(preference, suggestions, matches, recommended);
    }

    private static Companion record(Person person) {
        Companion companion = new Companion();
        companion.name = person.name;
        companion.level = person.level;
        return companion;
    }

    /** Tells someone Bluetooth recorded nearby about a new post. They still apply, and the author still approves. */
    public void inviteCompanion(String actor, String key, long newId) {
        RecruitmentDto post = requireOwnPartnerPost(actor, newId);
        String companion = proximity.companions(actor).entrySet().stream()
                .filter(entry -> entry.getValue().key.equals(key)).map(Map.Entry::getKey).findFirst()
                .orElseThrow(() -> missing("함께 운동한 기록이 있는 회원을 찾을 수 없습니다."));
        alerts.invite(companion, "함께 운동한 회원의 파트너 모집 · " + post.title, post.clubId, newId);
    }

    private RecruitmentDto requireOwnPartnerPost(String actor, long id) {
        RecruitmentDto post = recruitments.requirePost(id);
        recruitments.requireOwner(post, actor);
        if (post.type != Type.PARTNER || post.state != State.OPEN) throw conflict("모집 중인 파트너 모집으로만 초대할 수 있습니다.");
        return post;
    }

    /** Tells an earlier partner about a new post. They still apply, and the author still approves. */
    public void invite(String actor, long previousId, long newId) {
        RecruitmentDto post = requireOwnPartnerPost(actor, newId);
        List<String> partners = posts.partnerMatches(actor).stream()
                .filter(match -> match.post.id == previousId && previousId != newId)
                .map(match -> match.partnerActor).collect(Collectors.toList());
        if (partners.isEmpty()) throw missing("이전에 확정된 파트너를 찾을 수 없습니다.");
        for (String partner : partners) alerts.invite(partner, "이전 파트너의 새 모집 · " + post.title, post.clubId, newId);
    }

    public PartnerHome save(String actor, Preference input) {
        String location = text(input.location, "장소 키워드", 120, false);
        String format = text(input.format, "경기 방식", 24, false);
        String period = text(input.period, "활동 시간대", 16, false);
        if (!Set.of("", "SINGLES", "DOUBLES", "MIXED_DOUBLES").contains(format)) throw invalid("경기 방식을 선택해 주세요.");
        if (!Set.of("", "MORNING", "AFTERNOON", "EVENING").contains(period)) throw invalid("활동 시간대를 선택해 주세요.");
        preferences.save(actor, new Preference(location, format, period));
        return view(actor);
    }

    private List<String> reasons(Preference preference, RecruitmentDto post, Companion companion) {
        List<String> reasons = new ArrayList<>();
        if (companion != null) reasons.add("함께 운동한 날 " + companion.days + "일");
        if (!preference.location.isEmpty()
                && post.location.toLowerCase(Locale.ROOT).contains(preference.location.toLowerCase(Locale.ROOT))) {
            reasons.add("장소 일치");
        }
        if (!preference.format.isEmpty() && preference.format.equals(post.format)) reasons.add("경기 방식 일치");
        int hour = Instant.parse(post.startsAt).atZone(CLUB_ZONE).getHour();
        String period = hour < 12 ? "MORNING" : hour < 18 ? "AFTERNOON" : "EVENING";
        if (period.equals(preference.period)) reasons.add("시간대 일치");
        return reasons;
    }
}
